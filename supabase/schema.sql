-- OBRA CONTROL – Campo · esquema del servidor (Supabase / PostgreSQL)
-- Cómo usarlo: Supabase → SQL Editor → New query → pegar todo este archivo → Run.
-- Se puede volver a ejecutar sin perder datos.

-- ============ Perfiles y roles ============
create table if not exists public.perfiles (
  id uuid primary key references auth.users(id) on delete cascade,
  correo text,
  nombre text not null default '',
  cargo text not null default 'Supervisor',
  rol text not null default 'supervisor' check (rol in ('admin','supervisor')),
  activo boolean not null default false,
  creado_en timestamptz not null default now()
);

-- El primer usuario que se registra queda como administrador activo.
-- Los siguientes quedan como supervisores inactivos hasta que el administrador los active.
create or replace function public.nuevo_usuario() returns trigger
language plpgsql security definer set search_path = public as $$
declare primero boolean;
begin
  perform pg_advisory_xact_lock(4242);
  select not exists(select 1 from public.perfiles) into primero;
  insert into public.perfiles(id, correo, nombre, rol, activo)
  values (new.id, new.email, coalesce(new.raw_user_meta_data->>'nombre',''),
          case when primero then 'admin' else 'supervisor' end, primero)
  on conflict (id) do nothing;
  return new;
end $$;
drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created after insert on auth.users
  for each row execute function public.nuevo_usuario();

create or replace function public.es_admin() returns boolean
language sql stable security definer set search_path = public as $$
  select exists(select 1 from perfiles where id = auth.uid() and rol = 'admin' and activo)
$$;
create or replace function public.es_activo() returns boolean
language sql stable security definer set search_path = public as $$
  select exists(select 1 from perfiles where id = auth.uid() and activo)
$$;

-- ============ Miembros de cada proyecto ============
create table if not exists public.miembros (
  proyecto_id uuid not null,
  usuario uuid not null references public.perfiles(id) on delete cascade,
  asignado_por uuid default auth.uid(),
  asignado_en timestamptz not null default now(),
  primary key (proyecto_id, usuario)
);
create or replace function public.es_miembro(p uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select public.es_admin() or (public.es_activo() and exists(select 1 from miembros where proyecto_id = p and usuario = auth.uid()))
$$;

-- ============ Registros (proyectos, partidas, mediciones, visitas, fotos, incidencias) ============
create table if not exists public.registros (
  id uuid primary key,
  tipo text not null check (tipo in ('proyectos','partidas','mediciones','visitas','fotos','incidencias')),
  proyecto_id uuid not null,
  datos jsonb not null,
  version int not null default 1,
  creado_por uuid default auth.uid(),
  modificado_por uuid default auth.uid(),
  sync_en timestamptz not null default clock_timestamp()
);
create index if not exists registros_sync on public.registros(sync_en);
create index if not exists registros_proy on public.registros(proyecto_id);

create or replace function public.antes_de_guardar() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  new.sync_en := clock_timestamp();
  new.modificado_por := auth.uid();
  if tg_op = 'UPDATE' then
    new.creado_por := old.creado_por;
    new.tipo := old.tipo;
    new.proyecto_id := old.proyecto_id;
    -- Una medición validada queda bloqueada: solo se puede anular (o la corrige el administrador).
    if old.tipo = 'mediciones' and old.datos->>'estado' = 'validada'
       and coalesce((new.datos->>'anulado')::boolean,false) = false
       and new.datos is distinct from old.datos and not public.es_admin() then
      raise exception 'La medición ya está validada y no se puede cambiar';
    end if;
    -- Lo anulado no se "desanula".
    if coalesce((old.datos->>'anulado')::boolean,false) and not coalesce((new.datos->>'anulado')::boolean,false) then
      raise exception 'Un registro anulado no se puede reactivar';
    end if;
  end if;
  return new;
end $$;
drop trigger if exists registros_antes on public.registros;
create trigger registros_antes before insert or update on public.registros
  for each row execute function public.antes_de_guardar();

-- ============ Auditoría (solo inserción, nadie la puede editar ni borrar) ============
create table if not exists public.auditoria (
  id bigint generated always as identity primary key,
  en timestamptz not null default now(),
  usuario uuid default auth.uid(),
  accion text not null,
  tipo text, registro uuid, proyecto_id uuid,
  antes jsonb, despues jsonb
);
create or replace function public.auditar() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into auditoria(accion, tipo, registro, proyecto_id, antes, despues)
  values (lower(tg_op), new.tipo, new.id, new.proyecto_id,
          case when tg_op = 'UPDATE' then old.datos end, new.datos);
  return null;
end $$;
drop trigger if exists registros_audit on public.registros;
create trigger registros_audit after insert or update on public.registros
  for each row execute function public.auditar();

-- ============ Permisos (Row Level Security) ============
alter table public.perfiles  enable row level security;
alter table public.miembros  enable row level security;
alter table public.registros enable row level security;
alter table public.auditoria enable row level security;

drop policy if exists perfiles_ver on public.perfiles;
create policy perfiles_ver on public.perfiles for select using (id = auth.uid() or public.es_admin());
drop policy if exists perfiles_admin on public.perfiles;
create policy perfiles_admin on public.perfiles for update using (public.es_admin()) with check (public.es_admin());

drop policy if exists miembros_ver on public.miembros;
create policy miembros_ver on public.miembros for select using (usuario = auth.uid() or public.es_admin());
drop policy if exists miembros_alta on public.miembros;
create policy miembros_alta on public.miembros for insert with check (public.es_admin());
drop policy if exists miembros_baja on public.miembros;
create policy miembros_baja on public.miembros for delete using (public.es_admin());

drop policy if exists registros_ver on public.registros;
create policy registros_ver on public.registros for select using (public.es_miembro(proyecto_id));
-- Proyectos y partidas: solo el administrador. Lo demás: cualquier miembro activo del proyecto.
drop policy if exists registros_alta on public.registros;
create policy registros_alta on public.registros for insert with check (
  case when tipo in ('proyectos','partidas') then public.es_admin() else public.es_miembro(proyecto_id) end);
drop policy if exists registros_cambio on public.registros;
create policy registros_cambio on public.registros for update
  using (case when tipo in ('proyectos','partidas') then public.es_admin() else public.es_miembro(proyecto_id) end)
  with check (case when tipo in ('proyectos','partidas') then public.es_admin() else public.es_miembro(proyecto_id) end);
-- No hay política de borrado: nada se borra, se anula.

drop policy if exists auditoria_ver on public.auditoria;
create policy auditoria_ver on public.auditoria for select using (public.es_admin());

-- Al usuario no se le permite cambiar su propio rol desde la app.
revoke update on public.perfiles from anon, authenticated;
grant update (nombre, cargo, rol, activo) on public.perfiles to authenticated;
revoke all on public.auditoria from anon;
revoke insert, update, delete on public.auditoria from authenticated;
grant select on public.auditoria to authenticated;

-- ============ Fotos (Storage) ============
insert into storage.buckets (id, name, public) values ('fotos','fotos', false)
  on conflict (id) do nothing;
create or replace function public.proyecto_de_ruta(ruta text) returns uuid
language sql immutable as $$
  select case when split_part(ruta,'/',1) ~ '^[0-9a-f-]{36}$' then split_part(ruta,'/',1)::uuid end
$$;
drop policy if exists fotos_ver on storage.objects;
create policy fotos_ver on storage.objects for select to authenticated
  using (bucket_id = 'fotos' and public.es_miembro(public.proyecto_de_ruta(name)));
drop policy if exists fotos_subir on storage.objects;
create policy fotos_subir on storage.objects for insert to authenticated
  with check (bucket_id = 'fotos' and public.es_miembro(public.proyecto_de_ruta(name)));
drop policy if exists fotos_reemplazar on storage.objects;
create policy fotos_reemplazar on storage.objects for update to authenticated
  using (bucket_id = 'fotos' and public.es_miembro(public.proyecto_de_ruta(name)));

-- ============ Acceso de la app a las tablas (Data API) ============
-- Necesario en proyectos donde Supabase no expone tablas nuevas automáticamente.
grant usage on schema public to anon, authenticated;
grant select on public.perfiles, public.miembros, public.registros, public.auditoria to authenticated;
grant insert, update on public.registros to authenticated;
grant insert, delete on public.miembros to authenticated;
grant update (nombre, cargo, rol, activo) on public.perfiles to authenticated;
grant execute on function public.es_admin(), public.es_activo(), public.es_miembro(uuid), public.proyecto_de_ruta(text) to authenticated;

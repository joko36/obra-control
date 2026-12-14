-- Arreglo: dar acceso a la app y marcar al administrador.
grant usage on schema public to anon, authenticated;
grant select on public.perfiles, public.miembros, public.registros, public.auditoria to authenticated;
grant insert, update on public.registros to authenticated;
grant insert, delete on public.miembros to authenticated;
grant update (nombre, cargo, rol, activo) on public.perfiles to authenticated;
grant execute on function public.es_admin(), public.es_activo(), public.es_miembro(uuid), public.proyecto_de_ruta(text) to authenticated;
insert into public.perfiles (id, correo, nombre, rol, activo)
select id, email, coalesce(raw_user_meta_data->>'nombre',''), 'admin', true
from auth.users where email = 'joko36@gmail.com'
on conflict (id) do update set rol = 'admin', activo = true;
select correo, rol, activo from public.perfiles;

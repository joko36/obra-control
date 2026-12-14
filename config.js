// Conexión al servidor (Supabase). La llave "anon/publishable" es pública por diseño:
// la seguridad la dan los permisos (RLS) definidos en supabase/schema.sql.
// Si se dejan vacíos, la app funciona solo en el teléfono, sin cuentas.
window.OBRA_CONFIG = {
  url: 'https://hsalkmhzfgrjxdsepeff.supabase.co',
  key: 'sb_publishable_3WaGIHktAttiw6onwUYSsA_50ZoMWQ6'
};

// Conexión al servidor (Supabase). La llave "anon/publishable" es pública por diseño:
// la seguridad la dan los permisos (RLS) definidos en supabase/schema.sql.
// Si se dejan vacíos, la app funciona solo en el teléfono, sin cuentas.
window.OBRA_CONFIG = {
  url: '',
  key: ''
};

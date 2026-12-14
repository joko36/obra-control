# OBRA CONTROL – Campo

App de supervisión de obras para el teléfono: proyectos, partidas, mediciones, reportes de visita con firma, fotos con fecha y GPS, incidencias y bitácora. Funciona sin señal y se instala en la pantalla de inicio.

**Enlace:** https://joko36.github.io/obra-control/

## Instalar en iPhone
1. Abre el enlace en **Safari**.
2. Toca **Compartir** (cuadro con flecha hacia arriba).
3. Toca **Añadir a pantalla de inicio** y luego **Añadir**.
4. Abre la app desde su icono. Desde entonces funciona sin señal.

## Datos y respaldo
Los datos se guardan solo en cada teléfono. Usa **Ajustes → Exportar respaldo** para guardarlos en Archivos o iCloud, o enviarlos por WhatsApp o correo. Otro teléfono los carga con **Importar respaldo**.

## Cuentas y servidor (Supabase)
1. Crear un proyecto en supabase.com.
2. SQL Editor → New query → pegar `supabase/schema.sql` → Run.
3. Authentication → Sign In / Providers → Email: desactivar "Confirm email" (el administrador aprueba cada cuenta desde la app).
4. Poner el Project URL y la llave pública (anon / publishable) en `config.js`.

La primera cuenta que se crea queda como **administrador**. Las siguientes quedan pendientes hasta que el administrador las active en **Ajustes → Usuarios y accesos** y les asigne proyectos. Los supervisores solo ven sus proyectos y no pueden crear proyectos ni partidas. Nada se borra en el servidor y cada cambio queda en la tabla de auditoría.

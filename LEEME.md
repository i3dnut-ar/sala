# i3dNut SALA — v3 (Fase 2A: compartir en la nube)

Archivos (todos sueltos en la raíz del repositorio):
- index.html → la app completa
- config.js → ⚙️ ÚNICO archivo a editar: tu SUPABASE_URL y tu clave pública
- sw.js → service worker v3 (offline en Modo Avión; Supabase siempre por la red)
- manifest.webmanifest, icon-192.png, icon-512.png, apple-touch-icon.png, logo-sala.png
- supabase.sql → se pega UNA vez en Supabase → SQL Editor → Run

Seguridad: la clave de config.js es la "publishable"/"anon" (pública a propósito).
NUNCA pegues la "secret" ni la "service_role".
Para publicar una versión nueva: cambiá `i3dnut-sala-v3` por `v4` en sw.js.

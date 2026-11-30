# i3dNut SALA — v2

Archivos (todos sueltos en la raíz del repositorio):
- index.html → la app completa (HTML + CSS + JS, sin librerías externas)
- sw.js → service worker v2 (hace que abra sin internet / Modo Avión)
- manifest.webmanifest → datos para instalarla como app
- icon-192.png, icon-512.png, apple-touch-icon.png → íconos (Android / iPhone)
- logo-sala.png → logotipo del encabezado

Novedades v2: logo e íconos nuevos, el micrófono se apaga al terminar el ensayo,
nombre automático con día de la semana ("Ensayo Lunes 30/11 - 21:00").

Requisito: servirse por HTTPS (GitHub Pages).
Para publicar una versión nueva: cambiá `i3dnut-sala-v2` por `v3` en sw.js.

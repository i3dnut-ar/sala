# i3dNut SALA — MVP

Archivos (todos van juntos en la misma carpeta):
- index.html → la app completa (HTML + CSS + JS, sin librerías externas)
- sw.js → service worker (hace que abra sin internet)
- manifest.webmanifest + icon-192.png + icon-512.png → para instalarla como app

Requisito: tiene que servirse por HTTPS (GitHub Pages, Netlify, Cloudflare Pages o tu dominio).
El micrófono y el modo offline no funcionan abriendo el archivo directo desde el celular.

Para publicar una versión nueva: cambiá `i3dnut-sala-v1` por `v2` en sw.js.

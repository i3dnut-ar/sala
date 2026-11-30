# i3dNut SALA — v5 (Versión de Lanzamiento)

Novedad: 🤖 Corte Automático (Manos Libres) — gratis para todos.
- EN ESPERA → si el volumen supera la línea 4 s seguidos, arranca el tema (con 2 s de pre-buffer).
- 15 s de silencio (debajo de la línea) → corta y guarda el tema, y vuelve a EN ESPERA.
- Fragmentos de menos de 30 s de música se descartan solos (charlas, afinaciones).
- Sensibilidad: Sala Chica / Normal / Banda Fuerte (mueve la línea blanca del vúmetro).

Archivos de este paquete (subilos todos a la raíz del repo):
index.html, sw.js (v5), manifest.webmanifest, icon-192.png, icon-512.png,
apple-touch-icon.png, logo-sala.png, LEEME.md

⚠️ NO vienen config.js ni ventas.js: los tuyos quedan como están en GitHub.
Base de datos: no cambia. supabase-v4.sql sigue siendo la versión vigente.
Para publicar una versión nueva: cambiá `i3dnut-sala-v5` por `v6` en sw.js.

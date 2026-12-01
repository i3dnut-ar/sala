# i3dNut SALA — v6 (Versión Comercial Automática)

Novedades:
- 🕺 Avatares animados (Banda PRO): Rock Nacional, Heavy Metal, Folklore, Pop/Indie y Cumbia.
- 📱 Máximo 2 celulares por Código PRO.
- 💳 Cobro automático: Mercado Pago → Supabase crea el código → la app se activa sola.

Archivos para GitHub (este zip): index.html, sw.js (v6), manifest, íconos, logo, LEEME.md
⚠️ NO vienen config.js ni ventas.js: los tuyos quedan como están.

Para Supabase (archivos aparte, NO van a GitHub):
- supabase-v6.sql  → SQL Editor → Run (sobre la v4)
- mp-webhook       → Edge Function (ver guía)
Secrets de la Edge Function: MP_ACCESS_TOKEN, PRO_PRECIO_ARS (y opcional PRO_DIAS)

Comandos útiles (SQL Editor):
  select crear_codigo_pro('Banda amiga', 1);                                -- código de cortesía (1 mes)
  update codigos_pro set dispositivos = '{}' where codigo = 'PRO-...';      -- liberar los 2 celulares
  update codigos_pro set activo = false where codigo = 'PRO-...';           -- desactivar un código
  select codigo, email, vencimiento, dispositivos from codigos_pro where origen = 'mercadopago' order by creado desc;  -- ventas

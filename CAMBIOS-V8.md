# i3dNut SALA v8.0 · Renovación visual · Informe para auditoría

## 1. Base

- Repositorio: `i3dnut-ar/sala`, rama `main`.
- Commit base: `a189b706ba798387d9f9c5a9100a0a26ad6a27ab` ("Invalidar caché offline para actualizar SALA").
- Verificado el 22/12/2026 con `git ls-remote` contra GitHub. Los archivos de la copia local coinciden byte a byte con ese commit.
- No se hizo push, ni ramas, ni Pull Request, ni cambios en Supabase.

## 2. Archivos

| Archivo | Estado | Resumen |
|---|---|---|
| `index.html` | Modificado | Renovación visual, 5 skins, migración de skins viejos, Enter cierra teclado, pie v8.0 |
| `sw.js` | Modificado | Solo la línea `CACHE`: `i3dnut-sala-v7-3` → `i3dnut-sala-v8` |
| `LICENCIAS-FUENTES.txt` | Nuevo | Licencias de Anton (OFL), Inter (OFL), DSEG7 (OFL) y Permanent Marker (Apache 2.0) |
| `CAMBIOS-V8.md` | Nuevo | Este informe |
| `config.js`, `ventas.js`, `privacidad.html`, `manifest.webmanifest`, íconos, `supabase/`, `.github/` | Sin cambios | No se incluyen en el ZIP |

No se elimina ningún archivo del repositorio.

## 3. Cambios en `index.html` (lista completa del diff contra main)

1. **Línea 37 · script previo al pintado.** Traduce `vintage` → `oro` y `neon` → `naranja` antes de pintar, para evitar un parpadeo de colores. Solo asigna `data-skin`; no escribe nada.
2. **Líneas 48–55 de main · CSS.** Se quitan las variables de color de los skins `vintage` y `neon`.
3. **Bloque CSS nuevo (líneas 346–834).** Contiene:
   - Diseño estudio: paneles, display LCD, LEDs segmentados, teclas, fader, pad y menú «Más».
   - Adaptación al alto de pantalla.
   - Los 5 skins.
   - Las fuentes embebidas en base64.
   - El ajuste del panel Administrador para pantallas chicas.

   Solo selectores y propiedades CSS. En pantallas de menos de 760 px de alto se ocultan dos textos decorativos: la escala en dB del medidor y la ayuda bajo «Corte Manual/Automático». Ningún botón ni control queda oculto.
4. **Títulos «Administrador» y «Banda PRO».** El emoji se reemplaza por un ícono SVG. Se mantienen los ids `adminClose`, `proTitle` y `proClose`.
5. **Lista de beneficios PRO.** Cada emoji pasa a ser un ícono SVG, y el texto de skins cambia a «Skins Leyendas de Sala: Crunch, Stack, Reverb y Heladera». Los demás textos (links sin vencimiento, notas, avatares, 2 celulares) son los mismos.
6. **Pie.** `v7.2` → `v8.0`.
7. **Lista `SKINS`.** Ids nuevos: `fuego`, `naranja` (Crunch), `oro` (Stack), `americano` (Reverb) y `bajo` (Heladera).
8. **`applySkin`.** Se agregan `SKINS_ANTERIORES = { vintage: 'oro', neon: 'naranja' }` y la línea `id = SKINS_ANTERIORES[id] || id;`.
9. **Aviso para usuarios Free al tocar la perilla de skins.** Solo cambia el texto.
10. **Script nuevo al final.** Al tocar Enter o ✓ en un `input.name-input` fuera de un `<form>`, el campo pierde el foco y se cierra el teclado.
    - Afecta a `sessionName`, `detailName`, `cloudUrl`, `admNombre`, `recEmail`, `recPago` y `proCode`.
    - En main ninguno de esos campos tenía una acción con Enter, así que no se pisa ninguna función. Las notas usan un `<form>` y quedan excluidas.

**Comprobación automática.** Se tomó el JavaScript de la app desde `</footer>` hasta el final y se deshicieron solo los cambios 7, 8, 9 y 10. El resultado es idéntico byte a byte al de main.

## 4. Funciones confirmadas sin modificar

Son idénticas a main, según la comprobación anterior:

- **Plan PRO:** `Plan.load/save/activate/remove/revalidate`, la activación de códigos (`activar_codigo`), la recuperación por pago (`recuperar_por_pago`), la recuperación del código desde IndexedDB y el límite de 2 celulares.
- **Límites de tema:** `TOPIC_LIMIT_FREE = 5 * 60`, `TOPIC_LIMIT_PRO = 9 * 60` y `cutTopicAtLimit`.
- **Grabación:** `Rec` (inicio, pausa, reanudación, finalización, corte automático y marcas), `MediaRecorder` y `AudioEngine`.
- **Exportación y datos locales:** exportación WEBM/WAV y el almacenamiento `DB` (IndexedDB) con sus stores.
- **Nube:**
  - `Cloud`: `rpc`, `storageAction`, prepare/finalize, URLs firmadas y bucket `ensayos-privado`.
  - Enlaces compartidos (`openShared`) y la descarga privada.
- **Admin, pagos y medición:** panel `Admin` (permisos `Plan.pro.admin`), Mercado Pago (`Pago`) y Google Analytics 4 (`G-W3HBDL3RRN`, sin cambios).

## 5. Migración de skins

- **Regla:** `vintage` pasa a `oro` (Stack) y `neon` pasa a `naranja` (Crunch).
- **Usuarios Free:** quedan en `fuego` por la regla de main que ya existía (`applyPlanUI`).
- **Qué escribe:** al abrir, `applySkin` guarda el id nuevo en `localStorage['i3dnut-skin']` y en IndexedDB `settings/skin`, los mismos lugares que en main. No toca ninguna otra clave.
- **Repetición:** la traducción solo actúa sobre `vintage` o `neon`. Una vez guardado el id nuevo, las aperturas siguientes no cambian nada.

## 6. Service Worker y actualización

- **Lógica:** idéntica a main.
  - Supabase (`*.supabase.co` / `*.supabase.in`) y cualquier otro dominio externo no se interceptan.
  - Las peticiones que no son GET no se tocan.
  - `config.js`, `ventas.js` y `manifest` van primero por la red.
  - El resto se sirve desde la caché primero.
- **Cambio de nombre de caché:**
  - Al publicar, el SW nuevo descarga todo con `cache: 'reload'`.
  - Borra la caché `i3dnut-sala-v7-3` y toma control.
  - La app recarga sola con `controllerchange`.
  - La caché del SW no contiene datos del usuario: los ensayos están en IndexedDB y las preferencias en localStorage, que no se borran.
- **Primera apertura después de publicar:** el teléfono todavía muestra la v7 desde la caché. La v8 aparece al recargar sola, o al cerrar y abrir la app.
- **Tamaño:**
  - `index.html` pasa de 146.723 bytes (42.557 comprimido) a 388.131 bytes (204.695 comprimido).
  - Unos 200 KB son las 4 fuentes embebidas en base64. Están dentro del HTML para que funcionen sin señal.
  - Se descarga una vez por actualización; después abre desde la caché.
  - En una conexión móvil lenta, la primera carga tarda aproximadamente 1 a 2 segundos más.

## 7. Pruebas

### 7.1 Ejecutadas con resultado comprobado

Chromium (Playwright) en computadora, servidor local, `config.js` vacío y micrófono falso del navegador.

- **Grabación:**
  - Grabar, marcar tema, pausar (LCD titila, pad desactivado), reanudar y finalizar: OK.
  - Cambio Manual ↔ Automático, con la sensibilidad visible en Automático: OK.
- **Edición y exportación:**
  - Enter cierra el teclado; el nombre de tema editado queda guardado tras recargar: OK.
  - Menú «Más»: descarga WAV con el nombre correcto, y Borrar pide confirmación: OK.
- **Actualización real del SW, de v7.2 (main) a v8, en el mismo navegador:**
  - Caché `i3dnut-sala-v8` y pie v8.0: OK.
  - Se conservan ensayos, código PRO, modo, avatar, autor, sensibilidad e id de dispositivo: OK.
  - Al comparar todos los datos locales antes y después, solo cambia el skin: OK.
- **Migración, 3 aperturas seguidas:**
  - PRO vintage → oro, oro, oro.
  - PRO neon → naranja, naranja, naranja.
  - Free vintage → fuego, fuego, fuego.
  - PRO oro y PRO bajo se mantienen.
- **Skins:**
  - Un PRO recorre los 5 con la perilla, y el elegido persiste al recargar: OK.
  - Un Free que toca la perilla ve la hoja Banda PRO con el texto nuevo: OK.
- **Recuperación del código PRO desde IndexedDB cuando localStorage está incompleto:** OK.
- **Panel Administrador en 320 px:** las 3 cifras entran en pantalla (ancho de contenido igual al visible): OK.
- **Offline y pantallas chicas:**
  - Abre sin internet: OK.
  - Sin desplazamiento lateral en 320 px: OK.
- **Errores de JavaScript:** ninguno en todas las corridas.

### 7.2 Simuladas (el resultado vale para la interfaz, no para el servidor)

- **Activar código:** con `Cloud.rpc` reemplazado en la página por una respuesta OK, se llama `activar_codigo`, queda PRO y el botón muestra «PRO ✓».
- **Recuperar por número de operación:** con la misma simulación, se llaman `recuperar_por_pago` y `activar_codigo`, y queda PRO.
- **Enlace compartido con archivos privados:** con `get_ensayo` y `storageAction` simulados, se dibuja, se habilita la descarga y el audio se reproduce.
- **Panel Administrador:** con `admin_listar` simulado, abre y se ve completo.
- **Límites de tema:** el tiempo transcurrido se simuló adelantando el inicio del tema.
  - Free a 4:58: avisa a los 15 s y corta a 5 min.
  - PRO a 5:10: no corta.
  - PRO a 8:58: avisa y corta a 9 min.

### 7.3 Requieren Supabase real (no ejecutadas)

- Activación y recuperación de códigos con la base real, y el límite de 2 celulares.
- Subida PRO al bucket privado (prepare/finalize) y apertura del link en otro teléfono.
- Descarga del ensayo completo y cuotas de descarga.
- Pago con Mercado Pago y activación automática.
- Panel Administrador con datos reales.

### 7.4 Pendientes en teléfonos reales (no ejecutadas)

- Safari en iPhone y PWA instalada en iPhone.
- Chrome en Android y PWA instalada en Android.
- Micrófono real, pausa con pantalla bloqueada y modo avión.
- Temas completos reales de 5 y 9 minutos.
- Aspecto de fuentes, LCD y teclas en cada teléfono.

## 8. Riesgos conocidos

- Safari de iPhone no se pudo probar: es el principal pendiente visual.
- Peso de index.html: unos +160 KB comprimidos (ver punto 6).
- La primera apertura tras publicar muestra la v7 hasta que recarga.
- **Si se revierte a la v7 después de publicar:** quien eligió un skin nuevo vuelve a Fuego, porque la v7 no lo conoce. Solo afecta el color; no se pierden datos.
- Las cifras del panel Administrador muestran lo que devuelve `admin_listar`. Solo se cambió su diseño.

## 9. Checklist en el teléfono después del Merge

- [ ] iPhone Safari y Android Chrome: el pie dice v8.0.
- [ ] Grabación manual y automática, pausa y reanudación.
- [ ] Un tema de más de 5 min en Free y de más de 9 min en PRO se cortan solos.
- [ ] Activar un código PRO y recuperarlo.
- [ ] Subir un ensayo PRO y abrir el link en otro teléfono.
- [ ] Cambiar entre los 5 skins, cerrar y abrir la app: se mantiene.
- [ ] Modo avión: abre y graba.
- [ ] Panel Administrador.
- [ ] Si algo falla: botón Revert en el Pull Request.

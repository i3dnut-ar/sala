# Integración del cliente — pendiente (no pegar todavía en index.html)

La auditoría de `index.html` en `security/storage-private` confirma que el flujo actual:
- sube directamente a `storage/v1/object/ensayos/...`;
- guarda URLs públicas en `temas`;
- abre esas URLs en el reproductor y en la descarga.

No se debe reemplazar parcialmente `uploadFile()`, `uploadSession()` ni `openShared()`.
Hacerlo ahora dejaría ensayos nuevos inaccesibles o rompería enlaces ya compartidos.

## Cambio completo que prepararemos en la siguiente entrega
1. `prepare`: el cliente envía metadatos; la Edge Function valida plan y cuotas y devuelve rutas únicas + signed upload tokens.
2. Subida directa a `ensayos-privado` con `uploadToSignedUrl()`; concurrencia inicial máxima 3 y reintento individual.
3. `finalize`: el servidor comprueba todos los objetos y registra el ensayo una sola vez.
4. `access`: el enlace de ensayo solicita URLs de lectura firmadas; el cliente las usa para audio y descarga.
5. Compatibilidad: los ensayos viejos continúan leyendo sus URLs públicas durante la transición.

## Criterios de aceptación
- `service_role` nunca aparece en el frontend ni en GitHub.
- No se publica un ensayo si falta un archivo.
- Reintentar no duplica registros ni vuelve a subir archivos correctos.
- El reproductor mantiene seek/Range en Safari iOS y Android.
- Los enlaces antiguos siguen funcionando.

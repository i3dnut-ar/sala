# Integración del cliente — implementada en rama de trabajo

**Estado:** código integrado; pendiente de validación en entorno Supabase de prueba.  
**Fecha:** 21-12-2026  
**Rama:** `security/storage-private`

## Cambios incluidos

- `index.html` utiliza la Edge Function `sala-storage` para solicitar autorización, finalizar la carga y obtener URLs firmadas.
- Los archivos se suben directamente desde el navegador al bucket privado `ensayos-privado`; el audio no atraviesa la Edge Function.
- Concurrencia inicial limitada a 3 subidas.
- Los nuevos metadatos guardan `storage_path` y `storage_bucket`, no una URL firmada permanente.
- La vista compartida solicita URLs de lectura y descarga temporales para rutas privadas.
- Los ensayos anteriores que conservan `url` pública siguen usando la ruta de lectura antigua.
- No se modificó `sw.js`, el flujo de notas ni el RPC de pagos.

## Contrato de Edge Function

Nombre: `sala-storage`

- `prepare`: valida solicitud, formato, MIME, tamaño, plan PRO cuando se envía código, registra una sesión y entrega tokens de subida.
- `finalize`: comprueba que existan todos los objetos con el tamaño esperado, crea el registro del ensayo y confirma la sesión.
- `access`: valida el ensayo y entrega URLs firmadas de reproducción y descarga con TTL inicial de 600 segundos.

## Pendientes antes de probar

1. Revisar los orígenes CORS reales usados por la app y agregarlos explícitamente si falta alguno.
2. Confirmar en un proyecto Supabase de prueba que la tabla `ensayos` incluye las columnas `codigo_pro` y `expira`, y que `get_ensayo` devuelve `expira` y los metadatos `temas`.
3. Confirmar la respuesta de `storage.info(path)` en la versión instalada de Storage y que el tamaño reportado coincide con el blob subido.
4. Verificar el endpoint de subida firmada y la forma de respuesta de `createSignedUploadUrl` en la versión de Supabase Storage.
5. Probar el flujo completo con archivos reales en iOS Safari y Android: carga, reintento, reproducción, seek, descarga y expiración.
6. Revisar el TTL de 10 minutos. Es un valor inicial para pruebas, no una decisión definitiva.
7. Agregar limpieza programada de sesiones vencidas y objetos huérfanos antes de producción.
8. Incorporar control de rate limiting/antiabuso para emisión de tokens.
9. Confirmar que el código PRO se valida contra la base real y que el dispositivo corresponde al titular. No se debe considerar `DEVICE_ID` del cliente como identidad fuerte.

## Restricciones

- No ejecutar la migración en Supabase de producción.
- No desplegar esta Edge Function en producción.
- No cambiar el bucket público `ensayos`.
- No migrar ni borrar audios existentes.
- No tocar Mercado Pago, RPC generales, retención Gratis/Pro ni permisos globales.
- `SUPABASE_SERVICE_ROLE_KEY` solo debe existir como secret de Edge Function; nunca en frontend, GitHub ni archivos descargables.

## Riesgos técnicos todavía abiertos

- La finalización es idempotente a nivel de reintento de la misma sesión, pero aún necesita una estrategia transaccional/atómica para evitar carreras entre dos solicitudes simultáneas.
- La validación de existencia y tamaño no verifica checksum del objeto.
- El código PRO se valida llamando a `activar_codigo`, que forma parte del modelo actual de dispositivos; requiere pruebas para confirmar que la renovación no altera indebidamente el cupo.
- La subida parcial puede dejar objetos huérfanos si el usuario abandona la sesión; falta la tarea de limpieza.
- La descarga y reproducción con URL firmada deben probarse en Safari iOS, especialmente seek/Range y expiración durante una reproducción.
- El acceso a enlaces antiguos permanece público mientras el bucket `ensayos` siga público, como parte de la transición.

## Criterio de salida

Esta rama contiene una primera integración de desarrollo, no una versión certificada ni lista para producción. Solo después de pruebas en un proyecto Supabase aislado, revisión de seguridad y aprobación explícita se podrá planificar un despliegue controlado.


## Guía de despliegue controlado

Ver `supabase/DEPLOY_STORAGE_PRIVADO.md` para el procedimiento paso a paso en el proyecto Supabase actual, con límites de alcance, comprobaciones y criterios de detención. La subida firmada del cliente usa PUT (commit `be4c2d21f4bcdce60e9428b7d20620426dffca4d`). La prueba real de Storage sigue pendiente; no considerar certificada esta integración hasta completar los casos en iOS/Android.

# i3dNut SALA — Migración a Storage privado

**Estado:** especificación técnica de trabajo  
**Fecha:** 21-12-2026  
**Repositorio:** `i3dnut-ar/sala`  
**Rama de trabajo prevista:** `security/storage-private`  
**Base revisada:** `main` en commit `b0e652e5dbe69031b217df1b75adcece58db68aa`

> Este documento no autoriza despliegues ni cambios en Supabase de producción. La implementación debe desarrollarse y probarse en una rama y en un proyecto/entorno de prueba antes de cualquier despliegue.

## 1. Objetivo

Eliminar la exposición permanente de los audios compartidos mediante URLs públicas de Storage, sin romper el flujo de grabación, reproducción, búsqueda, notas ni descarga individual que utiliza la persona que recibe un ensayo.

La migración debe ser gradual y reversible. No convertir directamente el bucket actual `ensayos` de público a privado: los registros existentes contienen URLs públicas y la app las consume directamente.

## 2. Alcance de esta etapa

Incluye:
- Crear un bucket nuevo y privado, inicialmente llamado `ensayos-privado`.
- Autorizar la creación de subidas desde una Edge Function.
- Permitir que el navegador suba directamente a Supabase Storage con un token de subida de un solo uso, sin enviar archivos de hasta 50 MiB a través de la Edge Function.
- Autorizar la reproducción y descarga mediante URLs firmadas de duración limitada.
- Guardar rutas internas de Storage en los metadatos del ensayo, en lugar de URLs públicas.
- Mantener compatibilidad con ensayos antiguos durante la transición.
- Agregar pruebas y pasos de despliegue/rollback documentados.

Fuera de alcance:
- Cambios a permisos SQL/RPC generales, funciones de administración o Mercado Pago.
- Cambios en política de retención Gratis/Pro.
- Activar ahora la retención Gratis de 48 horas.
- Migrar o borrar archivos existentes en producción.
- Cambiar el bucket público actual o deshabilitarlo.
- Añadir un servidor permanente o un servicio pago adicional.

## 3. Estado conocido y restricciones

Hallazgos de la auditoría previa:
- El bucket actual `ensayos` está configurado como público.
- Límite actual observado: 50 MiB por archivo.
- El cliente sube directamente a `storage/v1/object/ensayos`.
- El cliente construye URLs públicas y guarda esas URLs dentro de `temas` (JSONB).
- La subida utiliza `Cache-Control: 31536000` (un año).
- La página compartida usa la URL almacenada como `src` de `<audio>` y como destino de descarga.
- El Service Worker excluye Supabase de su caché, lo cual debe conservarse.
- Los audios antiguos deben seguir funcionando durante la migración.
- La clave `service_role` nunca puede aparecer en el frontend, repositorio público ni archivos descargables.

**Discrepancia de retención:** el código SQL observado asigna actualmente 7 días a ensayos Gratis. La decisión vigente en Notion indica que la política Gratis de 48 horas se implementará cuando SALA Pro esté publicada y operativa. No cambiar retención ni expiración en esta migración.

**Fuente de referencia:** auditoría estática del repositorio `main` y snapshot de Supabase compartido por el usuario, 21-12-2026. La auditoría estática no certifica por sí sola el estado completo del proyecto Supabase desplegado.

## 4. Arquitectura objetivo

### 4.1 Bucket privado

Crear `ensayos-privado` con:
- `public = false`.
- Límite de tamaño equivalente al límite funcional vigente, sujeto a validar si 50 MiB es el límite correcto por objeto.
- Lista explícita de MIME types admitidos, alineada con los formatos realmente producidos por la app.
- Políticas mínimas necesarias; no conceder lectura pública.
- Sin políticas de lectura para `anon` o `authenticated` que permitan listar o descargar objetos libremente.

No modificar `ensayos` durante esta etapa.

### 4.2 Edge Function: `storage-authorize`

Responsabilidad: autenticar/validar la solicitud y entregar una autorización limitada. Debe usar `SUPABASE_SERVICE_ROLE_KEY` exclusivamente como secret del entorno Edge Function.

Contrato propuesto (JSON):

**Acción `create-upload`**
Entrada:
```json
{
  "action": "create-upload",
  "ensayoId": "identificador-del-ensayo",
  "files": [
    {
      "path": "identificador-del-ensayo/01-nombre.m4a",
      "contentType": "audio/mp4",
      "size": 123456
    }
  ]
}
```

Salida:
```json
{
  "uploads": [
    {
      "path": "identificador-del-ensayo/01-nombre.m4a",
      "token": "TOKEN_DE_SUBIDA"
    }
  ]
}
```

La función debe:
1. Validar método HTTP, JSON, tamaño total y cantidad de archivos.
2. Validar `ensayoId` y cada ruta; rechazar rutas que no pertenezcan al ensayo indicado, segmentos `..`, barras inesperadas, nombres inválidos o extensiones no permitidas.
3. Validar MIME type y tamaño por archivo contra límites del servidor.
4. Consultar el ensayo en base de datos y comprobar que existe y que no está vencido, respetando las reglas actuales.
5. Comprobar que la operación corresponde a una subida permitida y que no se está sobrescribiendo un objeto existente.
6. Crear signed upload URLs/tokens con el SDK oficial de Supabase Storage.
7. Responder con `Cache-Control: no-store` y CORS limitado a los orígenes reales de la app.
8. No registrar tokens, claves, URLs firmadas ni contenido sensible en logs.

**Importante:** el cliente debe subir los bytes directamente a Storage usando el token de subida. La Edge Function no debe actuar como proxy de audio.

**Acción `create-read-urls`**
Entrada:
```json
{
  "action": "create-read-urls",
  "ensayoId": "identificador-del-ensayo",
  "paths": [
    "identificador-del-ensayo/01-nombre.m4a"
  ],
  "purpose": "playback"
}
```

Salida:
```json
{
  "expiresIn": 600,
  "files": [
    {
      "path": "identificador-del-ensayo/01-nombre.m4a",
      "signedUrl": "URL_FIRMADA_TEMPORAL"
    }
  ]
}
```

La función debe:
1. Validar el ensayo, su estado y expiración en el servidor.
2. Verificar que cada ruta pertenezca al ensayo solicitado y que el objeto exista en el bucket privado.
3. Limitar cantidad de rutas y validar `purpose` (`playback` o `download`).
4. Generar URLs firmadas con TTL inicial propuesto de 600 segundos (10 minutos), configurable en servidor.
5. No aceptar rutas arbitrarias de otros ensayos.
6. Devolver errores genéricos al cliente y detalles seguros en logs.

El TTL de 10 minutos es una hipótesis inicial para pruebas, no un valor definitivo. Debe probarse reproducción prolongada, seek/range, reintentos y renovación en iOS Safari y Android. Una URL firmada ya entregada puede seguir funcionando hasta su expiración; no equivale a revocación instantánea.

### 4.3 Modelo de datos

Para nuevos ensayos, conservar la estructura JSONB actual de `temas` en lo posible, pero guardar la ruta interna del objeto:
```json
{
  "n": 1,
  "nombre": "Tema",
  "storage_path": "ID_ENSAYO/01-tema.m4a",
  "storage_bucket": "ensayos-privado"
}
```

No guardar URLs firmadas en base de datos: vencen y deben generarse al abrir/renovar el acceso.

Compatibilidad temporal:
- Si el registro contiene `storage_path`, solicitar URL firmada.
- Si el registro antiguo contiene `url` pública y apunta al bucket `ensayos`, mantener el comportamiento anterior durante la transición.
- No borrar la propiedad `url` ni reescribir registros antiguos en esta etapa.
- Evitar que el cliente pueda elegir arbitrariamente bucket o ruta.

El esquema exacto de `temas` debe verificarse en el código antes de implementar para no romper campos adicionales.

## 5. Cambios de frontend previstos

Puntos conocidos a localizar y modificar con cambios mínimos:
- `uploadFile()` y `uploadSession()`.
- `publicUrl()` o helper equivalente.
- La serialización de `temas` al crear un ensayo.
- `openShared(id)` y la construcción de `<audio>` y enlaces de descarga.
- Renovación de URLs firmadas cuando la API devuelva 401/403/expiración, o antes de reintentar.
- Mantener reproducción, seek, notas, descarga individual y compatibilidad con enlaces antiguos.

No asumir que un `<audio>` que ya comenzó a reproducir podrá renovar automáticamente su URL: probar especialmente seek y cambio de tema después de expirar el token. Si se necesita renovación, obtener URL nueva y restaurar posición de reproducción con cuidado.

No modificar `sw.js` salvo que una prueba demuestre que es necesario. Debe seguir excluyendo las respuestas de Supabase del caché offline.

## 6. Migración gradual

**Fase A — Desarrollo aislado**
1. Crear rama `security/storage-private` desde el HEAD vigente de `main`.
2. Añadir esta especificación.
3. Implementar Edge Function y helpers de frontend en la rama.
4. Añadir pruebas unitarias/validaciones y documentación de variables de entorno.
5. No desplegar ni cambiar Supabase de producción.

**Fase B — Entorno de prueba**
1. Crear bucket privado de prueba.
2. Configurar secrets en el proyecto de prueba.
3. Desplegar Edge Function solo en el proyecto de prueba.
4. Probar subida, reproducción, seek, descarga, expiración, rutas manipuladas, archivos excesivos y errores de red.
5. Probar Safari iOS y Chrome Android.
6. Verificar que los ensayos antiguos siguen abriendo mediante el bucket público existente.

**Fase C — Producción, solo con aprobación explícita**
1. Confirmar backup/export de metadatos y plan de rollback.
2. Crear el bucket privado en producción.
3. Configurar secrets y desplegar Edge Function.
4. Activar subidas nuevas al bucket privado mediante release controlado.
5. Observar errores y consumo.
6. Migrar objetos antiguos en un proceso separado, con verificación de hash/tamaño y actualización controlada de metadatos.
7. Mantener el bucket público hasta comprobar que no quedan referencias necesarias.
8. Retirar acceso público únicamente después de validación y aprobación explícita.

## 7. Seguridad y abuso

- `service_role` solo en secrets del proyecto Supabase.
- Nunca confiar en `localStorage`, `DEVICE_ID`, flags del frontend ni estado visual Pro como autorización de servidor.
- Validar en servidor la existencia, vigencia y pertenencia de ensayo y rutas.
- Rechazar path traversal, bucket/path alternativos, sobrescritura no autorizada y MIME/size fuera de límites.
- Limitar cantidad de archivos por solicitud, tamaño total y frecuencia de emisión de tokens.
- Evitar enumeración de IDs y filtración de existencia de objetos mediante mensajes de error.
- CORS no es autenticación: no considerarlo control de acceso.
- Añadir rate limiting/controles antiabuso adecuados al mecanismo disponible; no asumir que una simple comprobación de IP es suficiente.
- Registrar eventos de autorización sin almacenar tokens ni URLs firmadas.
- Considerar que una URL firmada es un bearer token: quien la posea puede usarla hasta que expire.
- No introducir una dependencia de autenticación nueva ni cambiar el modelo de compartir sin analizar primero el flujo actual.

## 8. Pruebas de aceptación

### Subida
- [ ] Un ensayo válido obtiene token de subida.
- [ ] El navegador sube directamente a Storage privado.
- [ ] Un ensayo inexistente o vencido no obtiene token.
- [ ] No se permite escribir fuera de la carpeta del ensayo.
- [ ] Se rechazan MIME, extensión, tamaño y cantidad inválidos.
- [ ] No se permite sobrescribir un archivo existente salvo decisión explícita de diseño.
- [ ] `service_role` no aparece en bundle, HTML, JS ni respuestas.

### Lectura
- [ ] El destinatario abre el enlace compartido en navegador sin instalar la app.
- [ ] Se reproduce el audio en iOS Safari y Android.
- [ ] Seek/range funciona.
- [ ] Descarga individual funciona.
- [ ] La URL firmada vence y una renovación autorizada permite continuar.
- [ ] Un ensayo vencido no obtiene nuevas URLs.
- [ ] No se pueden solicitar archivos de otro ensayo.
- [ ] Un usuario sin URL firmada no puede leer objetos del bucket privado.
- [ ] Ensayos antiguos continúan funcionando durante la transición.

### Regresión
- [ ] Notas y marcas temporales siguen funcionando.
- [ ] Cambio entre temas funciona.
- [ ] Compartir un ensayo nuevo funciona.
- [ ] Grabación offline y sincronización posterior no se rompen.
- [ ] Service Worker no cachea URLs firmadas ni respuestas privadas.

## 9. Rollback

Antes de producción, documentar la versión exacta del frontend y Edge Function anterior.

Si la nueva subida o lectura falla:
1. Detener nuevas subidas privadas mediante feature flag/configuración de release.
2. Volver el frontend a la versión estable anterior.
3. Mantener el bucket privado y sus objetos intactos mientras se investiga.
4. No borrar datos ni deshabilitar el bucket público.
5. No revertir metadatos masivamente sin backup y verificación.
6. Registrar errores y causa raíz.

No eliminar ni convertir el bucket `ensayos` actual durante el rollback.

## 10. Pendientes técnicos antes de escribir código definitivo

- Confirmar el formato real de los objetos `temas` en `index.html` (todos los campos y variantes).
- Confirmar cómo se genera `ensayoId` y cómo se autoriza hoy una subida antes/después de crear el registro.
- Confirmar si la app permite añadir temas a un ensayo existente y cómo evita colisiones de nombres.
- Confirmar versión/API disponible del SDK de Supabase en el frontend y runtime Edge.
- Confirmar orígenes CORS reales (dominio Netlify y dominios adicionales usados).
- Definir si el destinatario del enlace compartido sigue siendo un portador del secreto del `ensayoId` o si se incorporará otro token de acceso. No asumir autenticación de usuario final.
- Definir política de expiración Pro por separado; no inferirla del comportamiento Gratis actual.

## 11. Criterio de cierre de esta etapa

La etapa se considera lista para revisión cuando:
- el código está en la rama de trabajo;
- las pruebas de entorno aislado pasan;
- el flujo antiguo y el nuevo conviven sin romper ensayos existentes;
- no hay secretos en el repositorio;
- se presenta un resumen de cambios y riesgos;
- no se despliega ni se toca producción hasta aprobación explícita.

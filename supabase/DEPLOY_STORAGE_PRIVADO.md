# Despliegue controlado — Storage privado de i3dNut SALA

**Objetivo:** habilitar la primera prueba real de Storage privado en el proyecto Supabase actual de SALA, conservando el bucket público `ensayos`, los audios existentes y `mp-webhook`.

**Autorización:** Luis autorizó el despliegue controlado el 21-12-2026 porque SALA sigue en etapa de prueba. Esta autorización no incluye borrar/migrar audios existentes, cambiar políticas del bucket `ensayos`, tocar pagos ni publicar el nuevo frontend en GitHub Pages.

## 0. Antes de empezar

- Trabajar sobre la rama GitHub `security/storage-private`.
- Confirmar que el proyecto Supabase seleccionado sea `i3dnut sala`.
- Tener instalado Supabase CLI y Docker (para validar/servir localmente si se desea).
- No copiar `service_role` en GitHub, frontend, mensajes ni archivos del repositorio.
- En esta primera etapa, probar únicamente con un ensayo nuevo de prueba y archivos pequeños.
- No probar códigos PRO todavía: `prepare` llama a `activar_codigo`, que puede modificar el registro de dispositivos. Primero usar Gratis; después probar PRO con un código de prueba autorizado.

## 1. Corregir/verificar la subida firmada

El cliente `index.html` usa el endpoint REST de Supabase Storage para subir con token firmado. La petición se preparó con método HTTP **PUT** y el encabezado Content-Type del audio. No agregar `x-upsert: true`.

## 2. Obtener el Project Ref

En Supabase Dashboard:
1. Abrir el proyecto `i3dnut sala`.
2. Ir a **Project Settings → General** (o la sección de referencia del proyecto).
3. Copiar el **Project ID / Reference ID**. No es una clave secreta.

En terminal, desde la raíz del repositorio clonado:

```bash
supabase login
supabase link --project-ref TU_PROJECT_REF
```

Confirmar visualmente en el dashboard que el proyecto vinculado es `i3dnut sala` antes de ejecutar cualquier comando de escritura.

## 3. Revisar migraciones pendientes antes de aplicarlas

La migración nueva es:

`supabase/migrations/202612210001_storage_private_foundation.sql`

Inspeccionar primero la lista local:

```bash
ls supabase/migrations
supabase migration list
```

**No ejecutar `supabase db push` a ciegas** si aparecen otras migraciones pendientes. Revisar cada una; si hay migraciones ajenas o desconocidas, detenerse y resolver el alcance antes de aplicar.

La migración nueva es aditiva:
- crea el bucket privado `ensayos-privado` (50 MiB; MIME de audio permitidos);
- crea `public.sala_upload_sessions`;
- activa RLS y deniega acceso directo a `anon` y `authenticated`;
- no cambia el bucket público `ensayos`, sus policies, la tabla `ensayos`, notas ni pagos.

Si la migración indicada es la única pendiente y el proyecto/ref está confirmado:

```bash
supabase db push
```

Luego comprobar en **Storage → Buckets** que existan ambos buckets:
- `ensayos` — PUBLIC (no modificar).
- `ensayos-privado` — PRIVATE.

En **Table Editor**, comprobar que exista `sala_upload_sessions` y que RLS esté habilitado.

## 4. Desplegar la Edge Function

Desde la raíz del repositorio:

```bash
supabase functions deploy sala-storage --project-ref TU_PROJECT_REF
```

La función requiere las variables de entorno:
- `SUPABASE_URL`
- `SUPABASE_SERVICE_ROLE_KEY`

Supabase suele proveerlas automáticamente a Edge Functions. Revisar **Edge Functions → Secrets** (o configuración de secrets del proyecto) y confirmar que estén disponibles. Si falta `SUPABASE_SERVICE_ROLE_KEY`, cargarla allí desde el panel seguro de Supabase o con el CLI; nunca pegarla en el chat ni commitearla.

No activar/desactivar globalmente la verificación JWT sin revisar el comportamiento de la app y los headers que envía.

## 5. Prueba funcional inicial

No publicar aún el `index.html` de esta rama en GitHub Pages. Primero validar backend:

1. En Supabase, comprobar que `sala-storage` aparece como desplegada y sin errores en Logs.
2. Desde la app de prueba (no desde el enlace público actual, que sigue usando `main`), crear un ensayo Gratis nuevo con un solo audio de pocos segundos.
3. Verificar en Storage que el objeto aparece dentro de `ensayos-privado`.
4. Verificar que se crea un registro en `sala_upload_sessions` con estado `confirmed` y un ensayo nuevo en `ensayos`.
5. Abrir el enlace compartido y comprobar reproducción, seek y descarga.
6. Probar el enlace desde Safari iOS y otro dispositivo/navegador.
7. Verificar que una URL pública del objeto privado no funciona sin firma y que la URL firmada sí funciona hasta expirar.

**No usar el ensayo real que Luis compartió el 21-12-2026 para pruebas destructivas.** Es un registro del flujo antiguo y debe seguir accesible.

## 6. Criterios para detenerse

Detener y guardar logs (sin publicar secretos) si:
- falla la migración o aparecen migraciones pendientes inesperadas;
- falta una variable de entorno;
- falla `prepare`, la subida firmada o `finalize`;
- el registro se crea sin todos los objetos;
- falla reproducción/seek/descarga;
- el flujo actual de ensayos anteriores deja de funcionar.

No borrar sesiones ni objetos manualmente durante la prueba inicial.

## 7. Qué queda fuera de esta etapa

- Cambiar `main` o publicar el nuevo frontend en GitHub Pages.
- Migrar o borrar objetos del bucket público `ensayos`.
- Modificar policies actuales, RPC de notas, pagos o `mp-webhook`.
- Implementar retención Gratis de 48 horas (la decisión vigente es esperar al lanzamiento operativo de Sala Pro).
- Limpieza programada de sesiones/objetos huérfanos, rate limiting y checksum: siguen pendientes antes de considerar producción.

## Estado de la rama

La integración inicial está en `security/storage-private`. El cliente se ajustó para usar PUT en la subida firmada (commit `be4c2d21f4bcdce60e9428b7d20620426dffca4d`). Esto corrige una duda del método HTTP, pero no sustituye una prueba real con Storage. Esta rama aún no está certificada para producción.

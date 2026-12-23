# Configuración de limpieza automática SALA

Esta configuración programa una llamada diaria a `sala-storage` para retirar únicamente objetos del bucket privado `ensayos-privado` que pertenezcan a ensayos vencidos. No borra filas de `public.ensayos`, no toca el bucket legado `ensayos` y no elimina objetos sin ruta privada explícita en los metadatos.

## Requisitos previos

1. Aplicar la migración `20261223170000_sala_private_cleanup.sql`.
2. Desplegar la versión de `sala-storage` que contiene la acción `cleanup`.
3. Crear tres secretos en Supabase Vault:
   - `sala_project_url`: URL del proyecto.
   - `sala_publishable_key`: clave publicable (no es una clave privilegiada).
   - `sala_cleanup_token`: token aleatorio de al menos 32 bytes.

## Inicializar el guard

Calcular SHA-256 hexadecimal del token aleatorio y reemplazar `<SHA256_HEX>` por ese hash. El token en claro solo se guarda en Vault, nunca en la tabla ni en Git.

```sql
insert into public.sala_cleanup_guard (id, token_hash)
values (1, '<SHA256_HEX>')
on conflict (id) do update
set token_hash = excluded.token_hash, updated_at = now();
```

## Programar ejecución diaria

Ejecutar después de crear los tres secretos y cargar el hash:

```sql
select cron.schedule(
  'sala-private-expired-audio-cleanup',
  '15 4 * * *',
  $job$
    select net.http_post(
      url := (select decrypted_secret from vault.decrypted_secrets where name = 'sala_project_url') || '/functions/v1/sala-storage',
      headers := jsonb_build_object(
        'Content-Type', 'application/json',
        'apikey', (select decrypted_secret from vault.decrypted_secrets where name = 'sala_publishable_key'),
        'x-sala-cleanup-token', (select decrypted_secret from vault.decrypted_secrets where name = 'sala_cleanup_token')
      ),
      body := '{"action":"cleanup"}'::jsonb
    );
  $job$
);
```

La tarea corre diariamente a las 04:15 UTC. Revisar ejecuciones en `cron.job_run_details` y respuestas de `net._http_response`. No ejecutar limpieza manual sobre el bucket legado.

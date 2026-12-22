-- i3dNut SALA — Auditoría de solo lectura previa a Storage privado
-- Fecha: 2026-12-22
-- Ejecutar en Supabase Dashboard > SQL Editor.
-- Este archivo SOLO consulta metadatos y definiciones. No crea, altera ni borra nada.
-- Antes de compartir resultados, revisar que no incluyan datos personales de usuarios.

-- 1) Definición, tipo de retorno y seguridad de las RPC usadas por SALA.
-- Incluye flujo PRO, administración, pagos y lectura de ensayos.
select
  n.nspname as schema_name,
  p.proname as function_name,
  pg_get_function_identity_arguments(p.oid) as arguments,
  pg_get_function_result(p.oid) as result_type,
  p.prosecdef as security_definer,
  p.provolatile as volatility,
  p.proconfig as function_settings,
  pg_get_functiondef(p.oid) as definition
from pg_proc p
join pg_namespace n on n.oid = p.pronamespace
where n.nspname = 'public'
  and p.proname in (
    'get_ensayo',
    'activar_codigo',
    'liberar_dispositivo',
    'estado_intento',
    'recuperar_por_pago',
    'admin_listar',
    'admin_crear_codigo',
    'admin_liberar',
    'admin_activo'
  )
order by p.proname, arguments;

-- 2) Permisos efectivos declarados para las RPC anteriores.
select
  n.nspname as schema_name,
  p.proname as function_name,
  pg_get_function_identity_arguments(p.oid) as arguments,
  coalesce(r.rolname, 'PUBLIC') as grantee,
  a.privilege_type,
  a.is_grantable
from pg_proc p
join pg_namespace n on n.oid = p.pronamespace
cross join lateral aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) a
left join pg_roles r on r.oid = a.grantee
where n.nspname = 'public'
  and p.proname in (
    'get_ensayo',
    'activar_codigo',
    'liberar_dispositivo',
    'estado_intento',
    'recuperar_por_pago',
    'admin_listar',
    'admin_crear_codigo',
    'admin_liberar',
    'admin_activo'
  )
order by p.proname, arguments, grantee, privilege_type;

-- 3) Columnas de tablas vinculadas al flujo de ensayos y códigos.
-- Permite comprobar especialmente ensayos.codigo_pro / expira y las tablas
-- que las RPC de códigos consultan o modifican (sin devolver filas de usuarios).
select
  table_schema,
  table_name,
  ordinal_position,
  column_name,
  data_type,
  is_nullable,
  column_default
from information_schema.columns
where table_schema = 'public'
  and table_name in (
    'ensayos',
    'codigos_pro',
    'dispositivos_pro',
    'intentos_pago',
    'pagos'
  )
order by table_name, ordinal_position;

-- 4) Políticas RLS y estado RLS de tablas relevantes.
select
  c.relname as table_name,
  c.relrowsecurity as rls_enabled,
  c.relforcerowsecurity as rls_forced,
  pol.polname as policy_name,
  pol.polcmd as command,
  pol.polroles::regrole[] as roles,
  pg_get_expr(pol.polqual, pol.polrelid) as using_expression,
  pg_get_expr(pol.polwithcheck, pol.polrelid) as with_check_expression
from pg_class c
join pg_namespace n on n.oid = c.relnamespace
left join pg_policy pol on pol.polrelid = c.oid
where n.nspname = 'public'
  and c.relname in (
    'ensayos',
    'codigos_pro',
    'dispositivos_pro',
    'intentos_pago',
    'pagos',
    'sala_upload_sessions'
  )
order by c.relname, pol.polname;

-- 5) Triggers sobre tablas relevantes (para detectar efectos indirectos).
select
  event_object_schema,
  event_object_table,
  trigger_name,
  action_timing,
  event_manipulation,
  action_statement
from information_schema.triggers
where event_object_schema = 'public'
  and event_object_table in (
    'ensayos',
    'codigos_pro',
    'dispositivos_pro',
    'intentos_pago',
    'pagos',
    'sala_upload_sessions'
  )
order by event_object_table, trigger_name, event_manipulation;

-- 6) Estado de buckets, sin listar objetos ni exponer rutas.
select id, name, public, file_size_limit, allowed_mime_types
from storage.buckets
where id in ('ensayos', 'ensayos-privado')
order by id;

-- 7) Estado de la tabla de sesiones: solo conteos por estado y expiración.
-- No devuelve IDs ni metadatos de sesiones.
select
  status,
  count(*) as sessions,
  count(*) filter (where expires_at < now()) as expired_sessions
from public.sala_upload_sessions
group by status
order by status;

-- SALA LAB only — security hardening for public browser flows.
-- All privileged RPCs are backend-only. Public app actions go through sala-storage.
begin;

-- Explicitly deny direct client access to internal tables.
revoke all on table public.codigos_pro, public.intentos_pago,
  public.sala_cleanup_guard, public.sala_download_limits
  from public, anon, authenticated;

drop policy if exists codigos_pro_deny_client on public.codigos_pro;
create policy codigos_pro_deny_client on public.codigos_pro
  for all to anon, authenticated using (false) with check (false);
drop policy if exists intentos_pago_deny_client on public.intentos_pago;
create policy intentos_pago_deny_client on public.intentos_pago
  for all to anon, authenticated using (false) with check (false);
drop policy if exists sala_cleanup_guard_deny_client on public.sala_cleanup_guard;
create policy sala_cleanup_guard_deny_client on public.sala_cleanup_guard
  for all to anon, authenticated using (false) with check (false);
drop policy if exists sala_download_limits_deny_client on public.sala_download_limits;
create policy sala_download_limits_deny_client on public.sala_download_limits
  for all to anon, authenticated using (false) with check (false);

-- Store only a one-way digest of the gateway-provided client IP for throttling.
create table if not exists public.sala_activation_limits (
  key_hash text primary key check (key_hash ~ '^[0-9a-f]{64}$'),
  window_started_at timestamptz not null default now(),
  attempts integer not null default 1 check (attempts >= 1)
);
alter table public.sala_activation_limits enable row level security;
revoke all on table public.sala_activation_limits from public, anon, authenticated;
drop policy if exists sala_activation_limits_deny_client on public.sala_activation_limits;
create policy sala_activation_limits_deny_client on public.sala_activation_limits
  for all to anon, authenticated using (false) with check (false);

create or replace function public.sala_allow_activation(p_ip_hash text)
returns boolean
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_attempts integer;
begin
  if p_ip_hash is null or p_ip_hash !~ '^[0-9a-f]{64}$' then
    return false;
  end if;

  insert into public.sala_activation_limits(key_hash, window_started_at, attempts)
  values (p_ip_hash, now(), 1)
  on conflict (key_hash) do update
    set window_started_at = case
          when public.sala_activation_limits.window_started_at <= now() - interval '15 minutes'
          then now() else public.sala_activation_limits.window_started_at end,
        attempts = case
          when public.sala_activation_limits.window_started_at <= now() - interval '15 minutes'
          then 1 else public.sala_activation_limits.attempts + 1 end
  returning attempts into v_attempts;

  return v_attempts <= 30;
end;
$$;
revoke all on function public.sala_allow_activation(text) from public, anon, authenticated;
grant execute on function public.sala_allow_activation(text) to service_role;

-- These RPCs are no longer public REST endpoints. The Edge Function calls them
-- with the project's service role after validating the request.
revoke all on function public.activar_codigo(text, text) from public, anon, authenticated;
revoke all on function public.liberar_dispositivo(text, text) from public, anon, authenticated;
revoke all on function public.get_ensayo(text) from public, anon, authenticated;
grant execute on function public.activar_codigo(text, text) to service_role;
grant execute on function public.liberar_dispositivo(text, text) to service_role;
grant execute on function public.get_ensayo(text) to service_role;

-- Service-role execution does not need SECURITY DEFINER; avoid bypassing RLS
-- from any future accidental caller with lower privileges.
alter function public.activar_codigo(text, text) security invoker;
alter function public.liberar_dispositivo(text, text) security invoker;
alter function public.get_ensayo(text) security invoker;
alter function public.sala_consume_download(text) security invoker;
alter function public.sala_cleanup_authorized(text) security invoker;

-- Share endpoint returns only fields the shared rehearsal UI consumes.
-- The random 16-character ID is validated and expired links reveal no media data.
create or replace function public.get_ensayo(p_id text)
returns json
language sql
stable
security invoker
set search_path = ''
as $$
  select case
    when e.expira is not null and e.expira <= now() then
      json_build_object(
        'id', e.id, 'nombre', e.nombre, 'fecha', e.fecha,
        'expirado', true, 'expira', e.expira
      )
    else
      json_build_object(
        'id', e.id,
        'nombre', e.nombre,
        'fecha', e.fecha,
        'duracion', e.duracion,
        'temas', coalesce((
          select json_agg(jsonb_strip_nulls(jsonb_build_object(
            'n', t.value->'n',
            'nombre', t.value->'nombre',
            'inicio', t.value->'inicio',
            'fin', t.value->'fin',
            'tipo', t.value->'tipo',
            'storage_path', t.value->'storage_path',
            'storage_bucket', t.value->'storage_bucket',
            'url', t.value->'url',
            'download_url', t.value->'download_url',
            'notas', t.value->'notas'
          )))
          from jsonb_array_elements(
            case when jsonb_typeof(e.temas) = 'array' then e.temas else '[]'::jsonb end
          ) as t(value)
        ), '[]'::json),
        'pro', e.codigo_pro is not null,
        'expira', e.expira,
        'notas', coalesce((
          select json_agg(json_build_object(
            'tema', n.tema_n, 's', n.segundo, 'texto', n.texto, 'autor', n.autor
          ) order by n.tema_n, n.segundo)
          from public.notas n where n.ensayo_id = e.id
        ), '[]'::json)
      )
  end
  from public.ensayos e
  where p_id ~ '^[A-Za-z0-9]{16}$'
    and e.id = p_id;
$$;

commit;

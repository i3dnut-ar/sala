-- Restrict the cleanup verifier to trusted backend calls only.
-- The Edge Function uses its service-role client (ctx.supabaseAdmin).
create or replace function public.sala_cleanup_authorized(p_token text)
returns boolean
language sql
security definer
set search_path = ''
as $$
  select coalesce(
    encode(extensions.digest(convert_to(p_token, 'UTF8'), 'sha256'), 'hex') =
    (select g.token_hash from public.sala_cleanup_guard g where g.id = 1),
    false
  );
$$;

revoke all on function public.sala_cleanup_authorized(text) from public, anon, authenticated;
grant execute on function public.sala_cleanup_authorized(text) to service_role;

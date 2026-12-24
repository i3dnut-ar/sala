-- i3dNut SALA — cuota de 6 descargas completas por ensayo Gratis.
begin;
create table if not exists public.sala_download_limits (
  ensayo_id text primary key,
  downloads_used integer not null default 0 check (downloads_used between 0 and 6),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.sala_download_limits enable row level security;
revoke all on table public.sala_download_limits from anon, authenticated;

create or replace function public.sala_consume_download(p_ensayo_id text)
returns table(allowed boolean, downloads_used integer, remaining integer)
language plpgsql security definer set search_path = ''
as $$
declare v_used integer;
begin
  if p_ensayo_id is null or length(p_ensayo_id) <> 16 then raise exception 'invalid_ensayo_id'; end if;
  insert into public.sala_download_limits(ensayo_id) values (p_ensayo_id) on conflict (ensayo_id) do nothing;
  update public.sala_download_limits as limits
     set downloads_used = limits.downloads_used + 1, updated_at = now()
   where limits.ensayo_id = p_ensayo_id and limits.downloads_used < 6
  returning limits.downloads_used into v_used;
  if found then
    return query select true, v_used, 6 - v_used;
  else
    select limits.downloads_used into v_used from public.sala_download_limits as limits where limits.ensayo_id = p_ensayo_id;
    return query select false, v_used, 0;
  end if;
end;
$$;
revoke all on function public.sala_consume_download(text) from public, anon, authenticated;
grant execute on function public.sala_consume_download(text) to service_role;
commit;

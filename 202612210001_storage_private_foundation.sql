-- i3dNut SALA — Storage privado: base aislada (v0.1)
-- PREPARACIÓN SOLAMENTE. No ejecutar en producción todavía.
-- No altera el bucket público `ensayos` ni las tablas/RPC existentes.

begin;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'ensayos-privado',
  'ensayos-privado',
  false,
  52428800,
  array['audio/mp4','audio/x-m4a','audio/aac','audio/webm','audio/ogg','audio/wav','audio/mpeg']
)
on conflict (id) do nothing;

create table if not exists public.sala_upload_sessions (
  id uuid primary key default gen_random_uuid(),
  ensayo_id text not null,
  status text not null default 'prepared'
    check (status in ('prepared','uploading','confirmed','expired','failed')),
  expected_files jsonb not null
    check (jsonb_typeof(expected_files) = 'array'
       and jsonb_array_length(expected_files) between 1 and 60),
  plan_snapshot text not null default 'unverified'
    check (plan_snapshot in ('unverified','free','pro')),
  created_at timestamptz not null default now(),
  expires_at timestamptz not null default (now() + interval '2 hours'),
  confirmed_at timestamptz,
  constraint sala_upload_sessions_ensayo_id_len
    check (char_length(ensayo_id) between 12 and 80)
);

create index if not exists sala_upload_sessions_status_expiry_idx
  on public.sala_upload_sessions (status, expires_at);

alter table public.sala_upload_sessions enable row level security;

-- Nadie desde el navegador puede leer ni modificar estas sesiones directamente.
revoke all on table public.sala_upload_sessions from anon, authenticated;
drop policy if exists sala_upload_sessions_deny_client on public.sala_upload_sessions;
create policy sala_upload_sessions_deny_client
  on public.sala_upload_sessions
  for all
  to anon, authenticated
  using (false)
  with check (false);

commit;

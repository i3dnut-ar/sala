-- i3dNut SALA: infraestructura para limpieza programada de audio privado vencido.
-- No borra ensayos ni objetos al aplicar esta migración.
create extension if not exists pg_cron with schema pg_catalog;
create extension if not exists pg_net with schema extensions;

create table if not exists public.sala_cleanup_guard (
  id smallint primary key check (id = 1),
  token_hash text not null check (token_hash ~ '^[0-9a-f]{64}$'),
  updated_at timestamptz not null default now()
);

alter table public.sala_cleanup_guard enable row level security;
revoke all on table public.sala_cleanup_guard from public, anon, authenticated;

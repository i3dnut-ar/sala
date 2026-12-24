-- SALA LAB only: schema baseline reconstructed from read-only metadata.
-- No production rows, credentials, storage objects, or payment settings are copied.
-- This migration is intentionally limited to the tables/functions required by
-- the existing LAB migrations and private upload flow.

begin;

create table if not exists public.codigos_pro (
  codigo text primary key,
  banda_nombre text not null,
  activo boolean not null default true,
  vencimiento date,
  creado timestamptz not null default now(),
  dispositivos text[] not null default '{}'::text[],
  email text,
  pago_id text,
  origen text not null default 'manual'
);

create unique index if not exists codigos_pro_pago_idx
  on public.codigos_pro (pago_id) where pago_id is not null;

create table if not exists public.ensayos (
  id text primary key,
  nombre text not null,
  fecha timestamptz not null,
  duracion numeric not null default 0,
  temas jsonb not null default '[]'::jsonb,
  creado timestamptz not null default now(),
  codigo_pro text,
  expira timestamptz
);

create table if not exists public.intentos_pago (
  id text primary key
    check (char_length(id) between 16 and 64),
  device_id text,
  estado text not null default 'pendiente',
  codigo text,
  pago_id text,
  email text,
  creado timestamptz not null default now()
);

create table if not exists public.notas (
  id bigint generated always as identity primary key,
  ensayo_id text not null references public.ensayos(id) on delete cascade,
  tema_n integer not null,
  segundo numeric not null check (segundo >= 0),
  texto text not null check (char_length(texto) between 1 and 140),
  autor text check (char_length(autor) <= 40),
  creado timestamptz not null default now()
);

create index if not exists notas_ensayo_idx on public.notas (ensayo_id);

alter table public.codigos_pro enable row level security;
alter table public.ensayos enable row level security;
alter table public.intentos_pago enable row level security;
alter table public.notas enable row level security;

create or replace function public._codigo_ok(p text)
returns boolean
language sql stable security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.codigos_pro
    where codigo = upper(trim(p))
      and activo
      and (vencimiento is null or vencimiento >= current_date)
  );
$$;

create or replace function public._ensayo_plan()
returns trigger
language plpgsql security definer
set search_path = ''
as $$
begin
  if new.codigo_pro is not null and public._codigo_ok(new.codigo_pro) then
    new.codigo_pro := upper(trim(new.codigo_pro));
    new.expira := null;
  else
    new.codigo_pro := null;
    new.expira := now() + interval '48 hours';
  end if;
  new.creado := now();
  return new;
end;
$$;

create or replace function public._nota_permitida(p_ensayo text, p_tema integer)
returns boolean
language sql stable security definer
set search_path = 'public'
as $$
  select exists (
    select 1 from public.ensayos e
    where e.id = p_ensayo
      and (e.expira is null or e.expira > now())
      and (
        e.codigo_pro is not null
        or (select count(*) from public.notas n
            where n.ensayo_id = e.id and n.tema_n = p_tema) < 3
      )
  );
$$;

drop trigger if exists ensayo_plan on public.ensayos;
create trigger ensayo_plan
before insert on public.ensayos
for each row execute function public._ensayo_plan();

drop policy if exists "app puede crear ensayos" on public.ensayos;
create policy "app puede crear ensayos"
on public.ensayos for insert to anon, authenticated
with check (
  char_length(id) between 12 and 40
  and char_length(nombre) between 1 and 120
  and jsonb_typeof(temas) = 'array'
  and jsonb_array_length(temas) between 1 and 300
);

drop policy if exists "banda puede agregar notas" on public.notas;
create policy "banda puede agregar notas"
on public.notas for insert to anon, authenticated
with check (public._nota_permitida(ensayo_id, tema_n));

revoke all on function public._ensayo_plan() from public, anon, authenticated;
revoke all on function public._codigo_ok(text) from public, anon, authenticated;

commit;

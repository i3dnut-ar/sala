-- =====================================================================
--  i3dNut SALA — Fase 2A: ensayos compartidos en la nube
--  Pegá TODO este archivo en Supabase → SQL Editor → New query → Run.
--  Se puede correr más de una vez sin romper nada.
-- =====================================================================

-- 1) Tabla de ensayos compartidos ------------------------------------
create table if not exists public.ensayos (
  id        text primary key,                 -- código único del link (?ensayo=...)
  nombre    text not null,                    -- ej: "Ensayo Lunes 30/11 - 21:00"
  fecha     timestamptz not null,             -- cuándo se grabó
  duracion  numeric not null default 0,       -- segundos totales
  temas     jsonb not null default '[]',      -- [{n, nombre, inicio, fin, url, tipo}]
  creado    timestamptz not null default now()
);

-- 2) Seguridad: la app puede CREAR ensayos, pero nadie puede listarlos,
--    editarlos ni borrarlos desde afuera. Solo se lee uno por su código.
alter table public.ensayos enable row level security;

drop policy if exists "app puede crear ensayos" on public.ensayos;
create policy "app puede crear ensayos" on public.ensayos
  for insert to anon, authenticated
  with check (
    char_length(id) between 12 and 40
    and char_length(nombre) between 1 and 120
    and jsonb_typeof(temas) = 'array'
    and jsonb_array_length(temas) between 1 and 300
  );

grant insert on table public.ensayos to anon, authenticated;
revoke select, update, delete on table public.ensayos from anon, authenticated;

-- 3) Lectura de UN ensayo por su código (lo que usa el link compartido)
create or replace function public.get_ensayo(p_id text)
returns json
language sql
stable
security definer
set search_path = public
as $$
  select row_to_json(e)
  from (select id, nombre, fecha, duracion, temas from public.ensayos where id = p_id) e;
$$;

revoke all on function public.get_ensayo(text) from public;
grant execute on function public.get_ensayo(text) to anon, authenticated;

-- 4) Bucket público de audios (máx. 50 MB por archivo, solo audio) ---
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('ensayos', 'ensayos', true, 52428800,
        array['audio/mp4','audio/x-m4a','audio/aac','audio/webm','audio/ogg','audio/wav','audio/mpeg'])
on conflict (id) do update
  set public = excluded.public,
      file_size_limit = excluded.file_size_limit,
      allowed_mime_types = excluded.allowed_mime_types;

-- 5) La app puede SUBIR audios al bucket (escuchar es público por el link;
--    no se pueden listar, reemplazar ni borrar archivos desde afuera)
drop policy if exists "app puede subir audios de ensayos" on storage.objects;
create policy "app puede subir audios de ensayos" on storage.objects
  for insert to anon, authenticated
  with check (bucket_id = 'ensayos');

-- Listo ✅  Si ves "Success. No rows returned", está todo configurado.

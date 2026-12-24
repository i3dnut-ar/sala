-- SALA LAB only: minimum public RPC surface for local rehearsal flows.
-- No payment, recovery, administrator or production integration RPCs are created.
begin;

create schema if not exists sala_private;
revoke all on schema sala_private from public;
grant usage on schema sala_private to anon, authenticated, service_role;

-- The note policy needs this helper, but it must not be exposed as a public RPC.
create or replace function sala_private.nota_permitida(p_ensayo text, p_tema integer)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.ensayos e
    where e.id = p_ensayo
      and (e.expira is null or e.expira > now())
      and (
        e.codigo_pro is not null
        or (
          select count(*)
          from public.notas n
          where n.ensayo_id = e.id and n.tema_n = p_tema
        ) < 3
      )
  );
$$;
revoke all on function sala_private.nota_permitida(text, integer) from public;
grant execute on function sala_private.nota_permitida(text, integer) to anon, authenticated;

drop policy if exists "banda puede agregar notas" on public.notas;
create policy "banda puede agregar notas"
on public.notas for insert to anon, authenticated
with check (sala_private.nota_permitida(ensayo_id, tema_n));

drop function if exists public._nota_permitida(text, integer);

-- Read-only public share endpoint. It returns only fields already intended for
-- the shared rehearsal page and refuses expired rehearsals.
create or replace function public.get_ensayo(p_id text)
returns json
language sql
stable
security definer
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
        'id', e.id, 'nombre', e.nombre, 'fecha', e.fecha,
        'duracion', e.duracion, 'temas', e.temas,
        'pro', e.codigo_pro is not null, 'expira', e.expira,
        'notas', coalesce((
          select json_agg(json_build_object(
            'tema', n.tema_n, 's', n.segundo,
            'texto', n.texto, 'autor', n.autor
          ) order by n.tema_n, n.segundo)
          from public.notas n where n.ensayo_id = e.id
        ), '[]'::json)
      )
  end
  from public.ensayos e
  where e.id = p_id;
$$;
revoke all on function public.get_ensayo(text) from public;
grant execute on function public.get_ensayo(text) to anon, authenticated;

-- Activation is intentionally local-only and uses only test codes created in
-- this disposable database. No payment webhook or code-generation RPC exists.
create or replace function public.activar_codigo(p_codigo text, p_device text)
returns json
language plpgsql
security definer
set search_path = ''
as $$
declare
  r public.codigos_pro%rowtype;
begin
  if p_device is null or char_length(p_device) not between 8 and 64 then
    return json_build_object('ok', false, 'error', 'dispositivo');
  end if;

  select * into r
  from public.codigos_pro
  where codigo = upper(trim(p_codigo))
  for update;

  if not found or not r.activo
     or (r.vencimiento is not null and r.vencimiento < current_date) then
    return json_build_object('ok', false, 'error', 'invalido');
  end if;

  if not (p_device = any(r.dispositivos)) then
    if cardinality(r.dispositivos) >= 2 and r.origen <> 'admin' then
      return json_build_object('ok', false, 'error', 'limite');
    end if;
    update public.codigos_pro
       set dispositivos = array_append(dispositivos, p_device)
     where codigo = r.codigo
     returning * into r;
  end if;

  return json_build_object(
    'ok', true, 'codigo', r.codigo, 'banda', r.banda_nombre,
    'vencimiento', r.vencimiento, 'admin', r.origen = 'admin',
    'dispositivos', case when r.origen = 'admin' then 1 else cardinality(r.dispositivos) end
  );
end;
$$;
revoke all on function public.activar_codigo(text, text) from public;
grant execute on function public.activar_codigo(text, text) to anon, authenticated;

-- Release only removes a device that is actually registered on the supplied
-- local test code. It cannot change any production subscription or device.
create or replace function public.liberar_dispositivo(p_codigo text, p_device text)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
begin
  if p_codigo is null or p_device is null
     or char_length(trim(p_codigo)) = 0
     or char_length(p_device) not between 8 and 64 then
    return false;
  end if;

  update public.codigos_pro
     set dispositivos = array_remove(dispositivos, p_device)
   where codigo = upper(trim(p_codigo))
     and p_device = any(dispositivos);

  return found;
end;
$$;
revoke all on function public.liberar_dispositivo(text, text) from public;
grant execute on function public.liberar_dispositivo(text, text) to anon, authenticated;

commit;

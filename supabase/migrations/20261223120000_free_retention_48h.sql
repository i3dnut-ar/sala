-- Mantiene la retención Free coherente con la política de SALA.
-- El trigger se ejecuta al insertar ensayos y, si queda en 7 días,
-- sobrescribe la expiración de 48 horas enviada por sala-storage.
create or replace function public._ensayo_plan()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $function$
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
end
$function$;

-- La función se ejecuta por el trigger, no debe exponerse como RPC pública.
revoke execute on function public._ensayo_plan() from public, anon, authenticated;

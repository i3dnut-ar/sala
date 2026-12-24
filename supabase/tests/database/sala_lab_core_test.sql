begin;
select plan(27);

-- Test fixtures are synthetic and live only inside this rolled-back test.
insert into public.codigos_pro(codigo,banda_nombre,activo,vencimiento,dispositivos,origen)
values
  ('LAB-CODE-VALID-001','Banda LAB',true,current_date + 30,'{}','manual'),
  ('LAB-CODE-EXPIRED-01','Banda expirada',true,current_date - 1,'{}','manual'),
  ('LAB-CODE-USED-001','Banda ocupada',true,current_date + 30,
    array['cel-AAAAAAAAAAAAAAAAAAAA','cel-BBBBBBBBBBBBBBBBBBBB'],'manual');

select is(
  (public.activar_codigo('LAB-CODE-VALID-001','cel-CCCCCCCCCCCCCCCCCCCC')->>'ok'),
  'true',
  'valid test code activates on first device'
);

select is(
  (public.activar_codigo('LAB-CODE-VALID-001','cel-CCCCCCCCCCCCCCCCCCCC')->>'ok'),
  'true',
  'same device can reactivate without duplicate registration'
);

select is(
  (select cardinality(dispositivos) from public.codigos_pro where codigo='LAB-CODE-VALID-001'),
  1,
  'same device is stored only once'
);

select is(
  (public.activar_codigo('LAB-CODE-VALID-001','cel-DDDDDDDDDDDDDDDDDDDD')->>'ok'),
  'true',
  'second device is accepted'
);

select is(
  (public.activar_codigo('LAB-CODE-VALID-001','cel-EEEEEEEEEEEEEEEEEEEE')->>'error'),
  'limite',
  'third device is rejected'
);

select is(
  (public.activar_codigo('LAB-CODE-EXPIRED-01','cel-FFFFFFFFFFFFFFFFFFFF')->>'error'),
  'invalido',
  'expired code is rejected'
);

select is(
  (public.activar_codigo('NO-SUCH-CODE','cel-GGGGGGGGGGGGGGGGGGGG')->>'error'),
  'invalido',
  'unknown code is rejected'
);

select is(
  (public.activar_codigo('LAB-CODE-VALID-001','short')->>'error'),
  'dispositivo',
  'malformed device id is rejected'
);

insert into public.ensayos(id,nombre,fecha,duracion,temas,codigo_pro)
values
 ('LABENSAYO0000001','Ensayo free LAB',now(),90,
  '[{"nombre":"Tema de prueba","storage_path":"LABENSAYO0000001/01-tema.m4a","storage_bucket":"ensayos-privado"}]'::jsonb,
  null),
 ('LABENSAYO0000002','Ensayo PRO LAB',now(),90,
  '[{"nombre":"Tema PRO"}]'::jsonb,
  'LAB-CODE-VALID-001');

select is(
  (select codigo_pro from public.ensayos where id='LABENSAYO0000001'),
  null::text,
  'free rehearsal does not retain a PRO code'
);

select ok(
  (select expira > now() and expira <= now() + interval '48 hours 1 minute'
   from public.ensayos where id='LABENSAYO0000001'),
  'free rehearsal expires after 48 hours'
);

select is(
  (select expira from public.ensayos where id='LABENSAYO0000002'),
  null::timestamptz,
  'valid PRO rehearsal does not expire'
);

select is(
  public.get_ensayo('LABENSAYO0000001')::jsonb->>'id',
  'LABENSAYO0000001',
  'active rehearsal is available by share id'
);

select is(
  public.get_ensayo('LABENSAYO999999')::jsonb,
  null::jsonb,
  'unknown rehearsal returns null'
);

select is(
  public.liberar_dispositivo('LAB-CODE-VALID-001','cel-CCCCCCCCCCCCCCCCCCCC'),
  true,
  'registered device can be released'
);

-- Private Storage and quota checks: all fixtures remain inside this rollback.
select is(
  (select public from storage.buckets where id='ensayos-privado'),
  false,
  'rehearsal bucket is private'
);

select ok(
  not has_table_privilege('anon','public.sala_upload_sessions','SELECT'),
  'anon cannot read upload sessions'
);

select ok(
  not has_function_privilege('anon','public.sala_consume_download(text)','EXECUTE'),
  'anon cannot consume download quota directly'
);

select ok(
  has_function_privilege('service_role','public.sala_consume_download(text)','EXECUTE'),
  'service role can consume download quota'
);

select is(
  (select allowed from public.sala_consume_download('LABENSAYO0000001')),
  true,
  'download quota allows download 1'
);
select is((select allowed from public.sala_consume_download('LABENSAYO0000001')), true, 'download quota allows download 2');
select is((select allowed from public.sala_consume_download('LABENSAYO0000001')), true, 'download quota allows download 3');
select is((select allowed from public.sala_consume_download('LABENSAYO0000001')), true, 'download quota allows download 4');
select is((select allowed from public.sala_consume_download('LABENSAYO0000001')), true, 'download quota allows download 5');
select is((select allowed from public.sala_consume_download('LABENSAYO0000001')), true, 'download quota allows download 6');
select is((select allowed from public.sala_consume_download('LABENSAYO0000001')), false, 'download quota blocks download 7');

select is(
  (select downloads_used from public.sala_download_limits where ensayo_id='LABENSAYO0000001'),
  6,
  'download counter never exceeds six'
);

-- The private helper must not be exposed as a callable public RPC.
select ok(
  not has_function_privilege('anon','public._codigo_ok(text)','EXECUTE'),
  'anon cannot execute internal code-validation helper'
);

select * from finish();
rollback;

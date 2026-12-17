-- Teste isolado do gatilho de payload em tabela temporária.
-- Execute em um banco Supabase local/de teste com o schema private atual carregado.
-- Não grava em tabelas permanentes nem altera dados de produção.

begin;

create temporary table cc_encrypted_record_validator_test (
  record_type text not null,
  data jsonb not null
) on commit drop;

create trigger cc_test_validate_payload
before insert on cc_encrypted_record_validator_test
for each row execute function private.validate_couple_record_payload();

do $test$
declare
  v_type text;
  v_payload jsonb;
begin
  -- Compatibilidade: todos os sete formatos legados continuam aceitos.
  insert into pg_temp.cc_encrypted_record_validator_test values
    ('alert', '{"sint":["ansiedade"],"lvl":1,"note":"x","date":"2026-12-17","time":"12:30","seen":false}'),
    ('wellbeing', '{"sint":["cansaço"],"mot":["trabalho"],"need":["descanso"],"lvl":2,"note":"x","date":"2026-12-17","time":"12:30","seen":false}'),
    ('note', '{"from":"ela","txt":"oi","date":"2026-12-17","time":"12:30","seen":false}'),
    ('idea', '{"c":"fil","ti":"Filme","note":"x","who":"ambos","done":false}'),
    ('mood', '{"date":"2026-12-17","value":3}'),
    ('cycle_history', '{"date":"2026-12-17"}'),
    ('libido', '{"date":"2026-12-17","role":"ela","value":3}');

  -- Envelope válido para cada categoria. Os bytes são sintéticos: o teste
  -- valida o contrato SQL, não a autenticação AES-GCM.
  foreach v_type in array array['alert','wellbeing','note','idea','mood','cycle_history'] loop
    insert into pg_temp.cc_encrypted_record_validator_test values
      (v_type, '{"version":1,"algorithm":"AES-GCM-256","epoch":1,"iv":"AAAAAAAAAAAAAAAA","ciphertext":"AAAAAAAAAAAAAAAAAAAAAA"}');
  end loop;

  insert into pg_temp.cc_encrypted_record_validator_test values
    ('libido', '{"version":1,"algorithm":"AES-GCM-256","epoch":1,"iv":"AAAAAAAAAAAAAAAA","ciphertext":"AAAAAAAAAAAAAAAAAAAAAA","role":"ela"}');

  -- Chaves extras e metadados inválidos devem ser recusados.
  begin
    insert into pg_temp.cc_encrypted_record_validator_test values
      ('mood', '{"version":1,"algorithm":"AES-GCM-256","epoch":1,"iv":"AAAAAAAAAAAAAAAA","ciphertext":"AAAAAAAAAAAAAAAAAAAAAA","date":"2026-12-17"}');
    raise exception 'Expected rejection: unexpected envelope key';
  exception when sqlstate '22023' then null;
  end;

  begin
    insert into pg_temp.cc_encrypted_record_validator_test values
      ('mood', '{"version":1,"algorithm":"AES-GCM-256","epoch":1,"iv":"short","ciphertext":"AAAAAAAAAAAAAAAAAAAAAA"}');
    raise exception 'Expected rejection: invalid IV';
  exception when sqlstate '22023' then null;
  end;

  begin
    insert into pg_temp.cc_encrypted_record_validator_test values
      ('mood', '{"version":1,"algorithm":"AES-GCM-256","epoch":1.5,"iv":"AAAAAAAAAAAAAAAA","ciphertext":"AAAAAAAAAAAAAAAAAAAAAA"}');
    raise exception 'Expected rejection: fractional epoch';
  exception when sqlstate '22023' then null;
  end;

  begin
    insert into pg_temp.cc_encrypted_record_validator_test values
      ('mood', '{"version":null,"algorithm":"AES-GCM-256","epoch":1,"iv":"AAAAAAAAAAAAAAAA","ciphertext":"AAAAAAAAAAAAAAAAAAAAAA"}');
    raise exception 'Expected rejection: null version';
  exception when sqlstate '22023' then null;
  end;

  begin
    insert into pg_temp.cc_encrypted_record_validator_test values
      ('mood', '{"version":1,"algorithm":"AES-CBC","epoch":1,"iv":"AAAAAAAAAAAAAAAA","ciphertext":"AAAAAAAAAAAAAAAAAAAAAA"}');
    raise exception 'Expected rejection: unknown algorithm';
  exception when sqlstate '22023' then null;
  end;

  begin
    insert into pg_temp.cc_encrypted_record_validator_test values
      ('mood', '{"version":1,"algorithm":"AES-GCM-256","epoch":2147483648,"iv":"AAAAAAAAAAAAAAAA","ciphertext":"AAAAAAAAAAAAAAAAAAAAAA"}');
    raise exception 'Expected rejection: epoch overflow';
  exception when sqlstate '22023' then null;
  end;

  begin
    insert into pg_temp.cc_encrypted_record_validator_test values
      ('mood', '{"version":1,"algorithm":"AES-GCM-256","epoch":1,"iv":"AAAAAAAAAAAAAAAA","ciphertext":"AAAAAAAAAAAAAAAAAAAAA!"}');
    raise exception 'Expected rejection: invalid ciphertext encoding';
  exception when sqlstate '22023' then null;
  end;

  begin
    insert into pg_temp.cc_encrypted_record_validator_test values
      ('libido', '{"version":1,"algorithm":"AES-GCM-256","epoch":1,"iv":"AAAAAAAAAAAAAAAA","ciphertext":"AAAAAAAAAAAAAAAAAAAAAA","role":"other"}');
    raise exception 'Expected rejection: invalid libido role';
  exception when sqlstate '22023' then null;
  end;

  begin
    insert into pg_temp.cc_encrypted_record_validator_test values
      ('unsupported', '{"version":1,"algorithm":"AES-GCM-256","epoch":1,"iv":"AAAAAAAAAAAAAAAA","ciphertext":"AAAAAAAAAAAAAAAAAAAAAA"}');
    raise exception 'Expected rejection: unsupported record category';
  exception when sqlstate '22023' then null;
  end;
end
$test$;

rollback;

-- Testa a RPC de migração em PostgreSQL descartável. Nenhuma tabela real é alterada.
BEGIN;

CREATE TABLE public.couple_records (
  id uuid primary key,
  couple_id uuid not null,
  record_type text not null,
  record_key text not null,
  data jsonb not null,
  created_by uuid,
  updated_by uuid,
  created_at timestamptz,
  updated_at timestamptz,
  revision integer not null default 1,
  crypto_epoch integer,
  deleted_at timestamptz,
  UNIQUE(couple_id,record_type,record_key)
);

ALTER TABLE public.couple_members
  ADD COLUMN joined_at timestamptz NOT NULL DEFAULT now();

CREATE TABLE public.couple_crypto_epochs (
  couple_id uuid NOT NULL,
  epoch integer NOT NULL,
  status text NOT NULL,
  PRIMARY KEY(couple_id,epoch)
);
CREATE TABLE public.couple_crypto_state (
  couple_id uuid PRIMARY KEY,
  current_epoch integer,
  status text NOT NULL
);
CREATE TABLE public.couple_crypto_epoch_members (
  couple_id uuid NOT NULL,
  epoch integer NOT NULL,
  user_id uuid NOT NULL,
  member_joined_at timestamptz NOT NULL,
  PRIMARY KEY(couple_id,epoch,user_id)
);
INSERT INTO public.couple_crypto_epochs(couple_id,epoch,status)
VALUES ('11111111-1111-4111-8111-111111111111',1,'active');
INSERT INTO public.couple_crypto_state(couple_id,current_epoch,status)
VALUES ('11111111-1111-4111-8111-111111111111',1,'keys_ready');
INSERT INTO public.couple_crypto_epoch_members(couple_id,epoch,user_id,member_joined_at)
SELECT '11111111-1111-4111-8111-111111111111',1,user_id,joined_at
FROM public.couple_members
WHERE couple_id='11111111-1111-4111-8111-111111111111'
  AND user_id='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';

CREATE OR REPLACE FUNCTION private.is_active_couple_member(p_couple_id uuid)
RETURNS boolean LANGUAGE sql STABLE SET search_path TO ''
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.couple_members cm
     WHERE cm.couple_id = p_couple_id
       AND cm.user_id = (SELECT auth.uid())
       AND cm.revoked_at IS NULL
  )
$$;

CREATE TRIGGER couple_records_stamp
BEFORE INSERT OR UPDATE ON public.couple_records
FOR EACH ROW EXECUTE FUNCTION private.stamp_shared_row();

CREATE TRIGGER couple_records_validate_libido_sharing
BEFORE INSERT OR UPDATE OF record_type,data,deleted_at ON public.couple_records
FOR EACH ROW EXECUTE FUNCTION private.validate_libido_sharing_consent();

CREATE TRIGGER couple_records_validate_payload
BEFORE INSERT OR UPDATE OF record_type,data ON public.couple_records
FOR EACH ROW EXECUTE FUNCTION private.validate_couple_record_payload();

DO $test$
DECLARE
  v_id uuid := '22222222-2222-4222-8222-222222222222';
  v_couple uuid := '11111111-1111-4111-8111-111111111111';
  v_new_key text := '33333333-3333-4333-8333-333333333333';
  v_revision integer;
  v_row public.couple_records%ROWTYPE;
BEGIN
  PERFORM pg_catalog.set_config('test.auth_uid','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',true);

  INSERT INTO public.couple_records(id,couple_id,record_type,record_key,data)
  VALUES (v_id,v_couple,'note','legacy-key-2026-12-17',
          '{"from":"ela","txt":"conteúdo legado"}');

  v_revision := public.migrate_legacy_couple_record(
    v_id,1,v_new_key,
    '{"version":1,"algorithm":"AES-GCM-256","epoch":1,"iv":"AAAAAAAAAAAAAAAA","ciphertext":"AAAAAAAAAAAAAAAAAAAAAA"}'
  );
  IF v_revision <> 2 THEN RAISE EXCEPTION 'Expected revision 2 after migration'; END IF;

  SELECT * INTO v_row FROM public.couple_records WHERE id = v_id;
  IF v_row.record_key <> v_new_key OR NOT (v_row.data ? 'ciphertext')
     OR v_row.revision <> 2
     OR v_row.crypto_epoch <> 1
     OR v_row.created_by <> 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid THEN
    RAISE EXCEPTION 'Migrated row did not preserve identity/audit invariants';
  END IF;

  -- A RPC não aceita uma época que não seja a época ativa do casal.
  BEGIN
    PERFORM public.migrate_legacy_couple_record(
      '88888888-8888-4888-8888-888888888888',1,
      'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
      '{"version":1,"algorithm":"AES-GCM-256","epoch":2,"iv":"AAAAAAAAAAAAAAAA","ciphertext":"AAAAAAAAAAAAAAAAAAAAAA"}'
    );
    RAISE EXCEPTION 'Expected inactive epoch rejection';
  EXCEPTION WHEN SQLSTATE '55000' THEN NULL;
  END;

  -- Repetição com revisão antiga não pode sobrescrever o envelope.
  BEGIN
    PERFORM public.migrate_legacy_couple_record(
      v_id,1,'44444444-4444-4444-8444-444444444444',
      '{"version":1,"algorithm":"AES-GCM-256","epoch":1,"iv":"AAAAAAAAAAAAAAAA","ciphertext":"BBBBBBBBBBBBBBBBBBBBBB"}'
    );
    RAISE EXCEPTION 'Expected stale revision rejection';
  EXCEPTION WHEN SQLSTATE '40001' THEN NULL;
  END;

  -- Um registro já cifrado não pode ser migrado novamente.
  BEGIN
    PERFORM public.migrate_legacy_couple_record(
      v_id,2,'44444444-4444-4444-8444-444444444444',
      '{"version":1,"algorithm":"AES-GCM-256","epoch":1,"iv":"AAAAAAAAAAAAAAAA","ciphertext":"BBBBBBBBBBBBBBBBBBBBBB"}'
    );
    RAISE EXCEPTION 'Expected already-encrypted rejection';
  EXCEPTION WHEN SQLSTATE '22023' THEN NULL;
  END;

  -- A função não pode migrar um registro de outro casal.
  INSERT INTO public.couple_records(id,couple_id,record_type,record_key,data)
  VALUES ('55555555-5555-4555-8555-555555555555',
          '66666666-6666-4666-8666-666666666666',
          'note','other-couple','{"from":"ela","txt":"x"}');
  BEGIN
    PERFORM public.migrate_legacy_couple_record(
      '55555555-5555-4555-8555-555555555555',1,
      '77777777-7777-4777-8777-777777777777',
      '{"version":1,"algorithm":"AES-GCM-256","epoch":1,"iv":"AAAAAAAAAAAAAAAA","ciphertext":"AAAAAAAAAAAAAAAAAAAAAA"}'
    );
    RAISE EXCEPTION 'Expected membership rejection';
  EXCEPTION WHEN SQLSTATE '42501' THEN NULL;
  END;

  -- UUID repetido na mesma categoria/casal é recusado pela constraint única.
  INSERT INTO public.couple_records(id,couple_id,record_type,record_key,data)
  VALUES ('88888888-8888-4888-8888-888888888888',v_couple,'note','another-legacy',
          '{"from":"ela","txt":"outro"}');
  BEGIN
    PERFORM public.migrate_legacy_couple_record(
      '88888888-8888-4888-8888-888888888888',1,v_new_key,
      '{"version":1,"algorithm":"AES-GCM-256","epoch":1,"iv":"AAAAAAAAAAAAAAAA","ciphertext":"CCCCCCCCCCCCCCCCCCCCCC"}'
    );
    RAISE EXCEPTION 'Expected duplicate opaque key rejection';
  EXCEPTION WHEN unique_violation THEN NULL;
  END;
END
$test$;

-- Mesmo que um cliente autenticado defina o GUC manualmente, não pode
-- aproveitar o bypass reservado ao contexto SECURITY DEFINER da RPC.
GRANT SELECT, UPDATE ON public.couple_records TO authenticated;
SET LOCAL ROLE authenticated;
SELECT pg_catalog.set_config('test.auth_uid','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',true);
SELECT pg_catalog.set_config('app.cc_secure_record_migration','on',true);
DO $direct_update$
BEGIN
  BEGIN
    UPDATE public.couple_records
       SET record_key = '99999999-9999-4999-8999-999999999999'
     WHERE id = '22222222-2222-4222-8222-222222222222';
    RAISE EXCEPTION 'Direct authenticated update unexpectedly changed immutable identity';
  EXCEPTION WHEN SQLSTATE '22000' THEN
    NULL;
  END;
END
$direct_update$;
RESET ROLE;

ROLLBACK;

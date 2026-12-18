-- Central de Casal: operação controlada para migrar um registro legado.
-- RASCUNHO: NÃO APLICAR EM PRODUÇÃO. Exige revisão e testes em PostgreSQL descartável.
-- A chamada recebe somente envelope já cifrado pelo dispositivo; nunca recebe plaintext.

-- Permite alterar record_key somente dentro da RPC SECURITY DEFINER abaixo.
-- O GUC é transaction-local e só é ativado após validar auth.uid(), membership,
-- revisão, estado legado e novo UUID. Clientes não recebem EXECUTE nesta função.
CREATE OR REPLACE FUNCTION private.stamp_shared_row()
RETURNS trigger
LANGUAGE plpgsql
SET search_path TO ''
AS $function$
DECLARE
  v_migration boolean := coalesce(
    pg_catalog.current_setting('app.cc_secure_record_migration', true) = 'on',
    false
  ) AND current_user = 'postgres';
BEGIN
  IF (SELECT auth.uid()) IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING errcode = '28000';
  END IF;

  IF TG_OP = 'INSERT' THEN
    NEW.created_by := (SELECT auth.uid());
    NEW.updated_by := (SELECT auth.uid());
    NEW.created_at := now();
    NEW.updated_at := now();
    NEW.revision := 1;
  ELSE
    IF NEW.couple_id IS DISTINCT FROM OLD.couple_id THEN
      RAISE EXCEPTION 'couple_id is immutable' USING errcode = '22000';
    END IF;

    IF TG_TABLE_NAME = 'couple_records' THEN
      IF NEW.id IS DISTINCT FROM OLD.id
         OR NEW.record_type IS DISTINCT FROM OLD.record_type
         OR (NEW.record_key IS DISTINCT FROM OLD.record_key AND NOT v_migration) THEN
        RAISE EXCEPTION 'Record identity fields are immutable' USING errcode = '22000';
      END IF;
    END IF;

    NEW.created_by := OLD.created_by;
    NEW.created_at := OLD.created_at;
    NEW.updated_by := (SELECT auth.uid());
    NEW.updated_at := now();
    NEW.revision := OLD.revision + 1;
  END IF;
  RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION public.migrate_legacy_couple_record(
  p_record_id uuid,
  p_expected_revision integer,
  p_new_record_key text,
  p_encrypted_data jsonb
)
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_user_id uuid := (SELECT auth.uid());
  v_couple_id uuid;
  v_revision integer;
  v_record_type text;
  v_old_data jsonb;
  v_target_epoch integer;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING errcode = '28000';
  END IF;
  IF p_record_id IS NULL OR p_expected_revision IS NULL OR p_expected_revision < 1
     OR p_new_record_key IS NULL
     OR p_new_record_key !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$'
     OR pg_catalog.jsonb_typeof(p_encrypted_data) IS DISTINCT FROM 'object'
     OR NOT (p_encrypted_data ?& array['version','algorithm','epoch','iv','ciphertext'])
     OR p_encrypted_data->'version' IS DISTINCT FROM '1'::jsonb
     OR p_encrypted_data->>'algorithm' IS DISTINCT FROM 'AES-GCM-256'
     OR pg_catalog.jsonb_typeof(p_encrypted_data->'epoch') IS DISTINCT FROM 'number'
     OR (p_encrypted_data->>'epoch') !~ '^[1-9][0-9]{0,9}$'
     OR pg_catalog.char_length(p_encrypted_data->>'epoch') > 10
     OR (pg_catalog.char_length(p_encrypted_data->>'epoch') = 10
         AND p_encrypted_data->>'epoch' > '2147483647')
     OR pg_catalog.jsonb_typeof(p_encrypted_data->'iv') IS DISTINCT FROM 'string'
     OR (p_encrypted_data->>'iv') !~ '^[A-Za-z0-9_-]{16}$'
     OR pg_catalog.jsonb_typeof(p_encrypted_data->'ciphertext') IS DISTINCT FROM 'string'
     OR pg_catalog.char_length(p_encrypted_data->>'ciphertext') NOT BETWEEN 22 AND 349547
     OR (p_encrypted_data->>'ciphertext') !~ '^[A-Za-z0-9_-]+$' THEN
    RAISE EXCEPTION 'Invalid encrypted migration request' USING errcode = '22023';
  END IF;

  v_target_epoch := (p_encrypted_data->>'epoch')::integer;

  SELECT couple_id, revision, record_type, data
    INTO v_couple_id, v_revision, v_record_type, v_old_data
    FROM public.couple_records
   WHERE id = p_record_id
   FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Record not found' USING errcode = 'P0002';
  END IF;
  IF NOT private.is_active_couple_member(v_couple_id) THEN
    RAISE EXCEPTION 'Active couple membership required' USING errcode = '42501';
  END IF;
  IF NOT EXISTS (
    SELECT 1
      FROM public.couple_crypto_state s
      JOIN public.couple_crypto_epochs e
        ON e.couple_id = s.couple_id AND e.epoch = s.current_epoch
      JOIN public.couple_crypto_epoch_members em
        ON em.couple_id = e.couple_id AND em.epoch = e.epoch
      JOIN public.couple_members cm
        ON cm.couple_id = em.couple_id
       AND cm.user_id = em.user_id
       AND cm.joined_at = em.member_joined_at
     WHERE s.couple_id = v_couple_id
       AND s.status = 'keys_ready'
       AND s.current_epoch = v_target_epoch
       AND e.status = 'active'
       AND em.user_id = v_user_id
       AND cm.revoked_at IS NULL
  ) THEN
    RAISE EXCEPTION 'Target crypto epoch is not active for this membership' USING errcode = '55000';
  END IF;
  IF v_revision <> p_expected_revision THEN
    RAISE EXCEPTION 'Record revision changed; reload before migration' USING errcode = '40001';
  END IF;
  IF v_old_data ? 'ciphertext' THEN
    RAISE EXCEPTION 'Record is not a legacy plaintext record' USING errcode = '22023';
  END IF;
  IF v_record_type NOT IN ('alert','wellbeing','note','idea','mood','cycle_history','libido') THEN
    RAISE EXCEPTION 'Unsupported record type' USING errcode = '22023';
  END IF;

  -- Trigger de payload valida o envelope. O trigger de libido continua validando
  -- o papel e o consentimento ativo do participante autenticado.
  PERFORM pg_catalog.set_config('app.cc_secure_record_migration', 'on', true);
  UPDATE public.couple_records
     SET record_key = p_new_record_key,
         data = p_encrypted_data,
         crypto_epoch = v_target_epoch
   WHERE id = p_record_id
     AND couple_id = v_couple_id
     AND revision = p_expected_revision
  RETURNING revision INTO v_revision;

  IF v_revision IS NULL THEN
    RAISE EXCEPTION 'Record changed during migration' USING errcode = '40001';
  END IF;
  RETURN v_revision;
END;
$function$;

REVOKE ALL ON FUNCTION public.migrate_legacy_couple_record(uuid, integer, text, jsonb) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.migrate_legacy_couple_record(uuid, integer, text, jsonb) TO authenticated;
COMMENT ON FUNCTION public.migrate_legacy_couple_record(uuid, integer, text, jsonb) IS
  'Migra atomicamente um registro legado para envelope cifrado e crypto_epoch ativo, validando snapshot de membership, revisão, consentimento e UUID opaco. RASCUNHO NÃO APLICADO.';

     OR pg_catalog.jsonb_typeof(p_encrypted_data->'iv') IS DISTINCT FROM 'string'
     OR (p_encrypted_data->>'iv') !~ '^[A-Za-z0-9_-]{16}
    RAISE EXCEPTION 'Invalid encrypted migration request' USING errcode = '22023';
  END IF;

  SELECT couple_id, revision, record_type, data
    INTO v_couple_id, v_revision, v_record_type, v_old_data
    FROM public.couple_records
   WHERE id = p_record_id
   FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Record not found' USING errcode = 'P0002';
  END IF;
  IF NOT private.is_active_couple_member(v_couple_id) THEN
    RAISE EXCEPTION 'Active couple membership required' USING errcode = '42501';
  END IF;
  IF v_revision <> p_expected_revision THEN
    RAISE EXCEPTION 'Record revision changed; reload before migration' USING errcode = '40001';
  END IF;
  IF v_old_data ? 'ciphertext' THEN
    RAISE EXCEPTION 'Record is not a legacy plaintext record' USING errcode = '22023';
  END IF;
  IF v_record_type NOT IN ('alert','wellbeing','note','idea','mood','cycle_history','libido') THEN
    RAISE EXCEPTION 'Unsupported record type' USING errcode = '22023';
  END IF;

  -- Trigger de payload valida o envelope. O trigger de libido continua validando
  -- o papel e o consentimento ativo do participante autenticado.
  PERFORM pg_catalog.set_config('app.cc_secure_record_migration', 'on', true);
  UPDATE public.couple_records
     SET record_key = p_new_record_key,
         data = p_encrypted_data
   WHERE id = p_record_id
     AND couple_id = v_couple_id
     AND revision = p_expected_revision
  RETURNING revision INTO v_revision;

  IF v_revision IS NULL THEN
    RAISE EXCEPTION 'Record changed during migration' USING errcode = '40001';
  END IF;
  RETURN v_revision;
END;
$function$;

REVOKE ALL ON FUNCTION public.migrate_legacy_couple_record(uuid, integer, text, jsonb) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.migrate_legacy_couple_record(uuid, integer, text, jsonb) TO authenticated;
COMMENT ON FUNCTION public.migrate_legacy_couple_record(uuid, integer, text, jsonb) IS
  'Migra atomicamente um registro legado para envelope cifrado, com membership, revisão, consentimento e UUID opaco. RASCUNHO NÃO APLICADO.';

     OR pg_catalog.jsonb_typeof(p_encrypted_data->'ciphertext') IS DISTINCT FROM 'string'
     OR pg_catalog.char_length(p_encrypted_data->>'ciphertext') NOT BETWEEN 22 AND 349547
     OR (p_encrypted_data->>'ciphertext') !~ '^[A-Za-z0-9_-]+
    RAISE EXCEPTION 'Invalid encrypted migration request' USING errcode = '22023';
  END IF;

  SELECT couple_id, revision, record_type, data
    INTO v_couple_id, v_revision, v_record_type, v_old_data
    FROM public.couple_records
   WHERE id = p_record_id
   FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Record not found' USING errcode = 'P0002';
  END IF;
  IF NOT private.is_active_couple_member(v_couple_id) THEN
    RAISE EXCEPTION 'Active couple membership required' USING errcode = '42501';
  END IF;
  IF v_revision <> p_expected_revision THEN
    RAISE EXCEPTION 'Record revision changed; reload before migration' USING errcode = '40001';
  END IF;
  IF v_old_data ? 'ciphertext' THEN
    RAISE EXCEPTION 'Record is not a legacy plaintext record' USING errcode = '22023';
  END IF;
  IF v_record_type NOT IN ('alert','wellbeing','note','idea','mood','cycle_history','libido') THEN
    RAISE EXCEPTION 'Unsupported record type' USING errcode = '22023';
  END IF;

  -- Trigger de payload valida o envelope. O trigger de libido continua validando
  -- o papel e o consentimento ativo do participante autenticado.
  PERFORM pg_catalog.set_config('app.cc_secure_record_migration', 'on', true);
  UPDATE public.couple_records
     SET record_key = p_new_record_key,
         data = p_encrypted_data
   WHERE id = p_record_id
     AND couple_id = v_couple_id
     AND revision = p_expected_revision
  RETURNING revision INTO v_revision;

  IF v_revision IS NULL THEN
    RAISE EXCEPTION 'Record changed during migration' USING errcode = '40001';
  END IF;
  RETURN v_revision;
END;
$function$;

REVOKE ALL ON FUNCTION public.migrate_legacy_couple_record(uuid, integer, text, jsonb) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.migrate_legacy_couple_record(uuid, integer, text, jsonb) TO authenticated;
COMMENT ON FUNCTION public.migrate_legacy_couple_record(uuid, integer, text, jsonb) IS
  'Migra atomicamente um registro legado para envelope cifrado, com membership, revisão, consentimento e UUID opaco. RASCUNHO NÃO APLICADO.';
 THEN
    RAISE EXCEPTION 'Invalid encrypted migration request' USING errcode = '22023';
  END IF;

  SELECT couple_id, revision, record_type, data
    INTO v_couple_id, v_revision, v_record_type, v_old_data
    FROM public.couple_records
   WHERE id = p_record_id
   FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Record not found' USING errcode = 'P0002';
  END IF;
  IF NOT private.is_active_couple_member(v_couple_id) THEN
    RAISE EXCEPTION 'Active couple membership required' USING errcode = '42501';
  END IF;
  IF v_revision <> p_expected_revision THEN
    RAISE EXCEPTION 'Record revision changed; reload before migration' USING errcode = '40001';
  END IF;
  IF v_old_data ? 'ciphertext' THEN
    RAISE EXCEPTION 'Record is not a legacy plaintext record' USING errcode = '22023';
  END IF;
  IF v_record_type NOT IN ('alert','wellbeing','note','idea','mood','cycle_history','libido') THEN
    RAISE EXCEPTION 'Unsupported record type' USING errcode = '22023';
  END IF;

  -- Trigger de payload valida o envelope. O trigger de libido continua validando
  -- o papel e o consentimento ativo do participante autenticado.
  PERFORM pg_catalog.set_config('app.cc_secure_record_migration', 'on', true);
  UPDATE public.couple_records
     SET record_key = p_new_record_key,
         data = p_encrypted_data
   WHERE id = p_record_id
     AND couple_id = v_couple_id
     AND revision = p_expected_revision
  RETURNING revision INTO v_revision;

  IF v_revision IS NULL THEN
    RAISE EXCEPTION 'Record changed during migration' USING errcode = '40001';
  END IF;
  RETURN v_revision;
END;
$function$;

REVOKE ALL ON FUNCTION public.migrate_legacy_couple_record(uuid, integer, text, jsonb) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.migrate_legacy_couple_record(uuid, integer, text, jsonb) TO authenticated;
COMMENT ON FUNCTION public.migrate_legacy_couple_record(uuid, integer, text, jsonb) IS
  'Migra atomicamente um registro legado para envelope cifrado, com membership, revisão, consentimento e UUID opaco. RASCUNHO NÃO APLICADO.';

-- TDD integration tests for encrypted quiz creation and private answer saves.
-- Requires crypto-quiz-encryption.sql fixtures in the same disposable PostgreSQL 17 DB.
\set ON_ERROR_STOP on

-- Authenticated creator creates a quiz without sending title/questions plaintext.
set role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','a1111111-1111-4111-8111-111111111111',false);
select public.create_couple_quiz_encrypted(
  'a8888888-8888-4888-8888-888888888888',
  'a4444444-4444-4444-8444-444444444444',
  'a2222222-2222-4222-8222-222222222222',
  1,
  '{"version":1,"algorithm":"AES-GCM-256","epoch":1,"iv":"AAAAAAAAAAAAAAAA","ciphertext":"ZZZZZZZZZZZZZZZZZZZZZZ"}'::jsonb,
  '{"version":1,"algorithm":"AES-GCM-256","epoch":1,"iv":"BBBBBBBBBBBBBBBB","ciphertext":"YYYYYYYYYYYYYYYYYYYYYY"}'::jsonb
) as quiz_id \gset
reset role;

-- Verify the stored row contains envelopes only, with no plaintext title/questions.
do $created_quiz$
begin
  if not exists (
    select 1 from public.couple_quizzes
    where id = (select id from public.couple_quizzes where title_envelope->>'ciphertext'='ZZZZZZZZZZZZZZZZZZZZZZ' limit 1)
      and created_by = 'a1111111-1111-4111-8111-111111111111'
      and recipient_id = 'a2222222-2222-4222-8222-222222222222'
      and crypto_epoch = 1
      and title is null and questions is null
      and title_envelope->>'ciphertext' = 'ZZZZZZZZZZZZZZZZZZZZZZ'
      and questions_envelope->>'ciphertext' = 'YYYYYYYYYYYYYYYYYYYYYY'
  ) then
    raise exception 'encrypted_quiz_was_not_created_ciphertext_only';
  end if;
end
$created_quiz$;

-- Non-member cannot create a quiz in the couple.
set role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','a3333333-3333-4333-8333-333333333333',false);
do $nonmember_create$
begin
  begin
    perform public.create_couple_quiz_encrypted(
      'b1111111-1111-4111-8111-111111111111',
      'a4444444-4444-4444-8444-444444444444',
      'a2222222-2222-4222-8222-222222222222',1,
      '{"version":1,"algorithm":"AES-GCM-256","epoch":1,"iv":"AAAAAAAAAAAAAAAA","ciphertext":"ZZZZZZZZZZZZZZZZZZZZZZ"}',
      '{"version":1,"algorithm":"AES-GCM-256","epoch":1,"iv":"BBBBBBBBBBBBBBBB","ciphertext":"YYYYYYYYYYYYYYYYYYYYYY"}'
    );
    raise exception 'nonmember_created_quiz';
  exception when insufficient_privilege then
    null;
  end;
end
$nonmember_create$;
reset role;

-- Creator cannot choose a recipient outside the active couple.
set role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','a1111111-1111-4111-8111-111111111111',false);
do $outsider_recipient$
begin
  begin
    perform public.create_couple_quiz_encrypted(
      'b2222222-2222-4222-8222-222222222222',
      'a4444444-4444-4444-8444-444444444444',
      'a3333333-3333-4333-8333-333333333333',1,
      '{"version":1,"algorithm":"AES-GCM-256","epoch":1,"iv":"AAAAAAAAAAAAAAAA","ciphertext":"ZZZZZZZZZZZZZZZZZZZZZZ"}',
      '{"version":1,"algorithm":"AES-GCM-256","epoch":1,"iv":"BBBBBBBBBBBBBBBB","ciphertext":"YYYYYYYYYYYYYYYYYYYYYY"}'
    );
    raise exception 'outsider_received_quiz';
  exception when insufficient_privilege then
    null;
  end;
end
$outsider_recipient$;

-- Reject malformed content envelopes and stale epochs.
do $bad_quiz_envelopes$
begin
  begin
    perform public.create_couple_quiz_encrypted(
      'b3333333-3333-4333-8333-333333333333',
      'a4444444-4444-4444-8444-444444444444',
      'a2222222-2222-4222-8222-222222222222',1,
      '{"version":1,"algorithm":"AES-GCM-256","epoch":1,"iv":"AAAAAAAAAAAAAAAA"}',
      '{"version":1,"algorithm":"AES-GCM-256","epoch":1,"iv":"BBBBBBBBBBBBBBBB","ciphertext":"YYYYYYYYYYYYYYYYYYYYYY"}'
    );
    raise exception 'malformed_title_envelope_accepted';
  exception when invalid_parameter_value then
    null;
  end;

  begin
    perform public.create_couple_quiz_encrypted(
      'b4444444-4444-4444-8444-444444444444',
      'a4444444-4444-4444-8444-444444444444',
      'a2222222-2222-4222-8222-222222222222',2,
      '{"version":1,"algorithm":"AES-GCM-256","epoch":2,"iv":"AAAAAAAAAAAAAAAA","ciphertext":"ZZZZZZZZZZZZZZZZZZZZZZ"}',
      '{"version":1,"algorithm":"AES-GCM-256","epoch":2,"iv":"BBBBBBBBBBBBBBBB","ciphertext":"YYYYYYYYYYYYYYYYYYYYYY"}'
    );
    raise exception 'stale_quiz_epoch_accepted';
  exception when check_violation then
    null;
  end;
end
$bad_quiz_envelopes$;
reset role;

-- Pending/rotating epoch cannot accept new quizzes.
update public.couple_crypto_state set status='rotation_required'
where couple_id='a4444444-4444-4444-8444-444444444444';
set role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','a1111111-1111-4111-8111-111111111111',false);
do $pending_create$
begin
  begin
    perform public.create_couple_quiz_encrypted(
      'c5555555-5555-4555-8555-555555555555',
      'a4444444-4444-4444-8444-444444444444',
      'a2222222-2222-4222-8222-222222222222',1,
      '{"version":1,"algorithm":"AES-GCM-256","epoch":1,"iv":"AAAAAAAAAAAAAAAA","ciphertext":"ZZZZZZZZZZZZZZZZZZZZZZ"}',
      '{"version":1,"algorithm":"AES-GCM-256","epoch":1,"iv":"BBBBBBBBBBBBBBBB","ciphertext":"YYYYYYYYYYYYYYYYYYYYYY"}'
    );
    raise exception 'pending_epoch_created_quiz';
  exception when check_violation then
    null;
  end;
end
$pending_create$;
reset role;
update public.couple_crypto_state set status='keys_ready'
where couple_id='a4444444-4444-4444-8444-444444444444';

-- The creator or a different participant cannot submit an answer for this quiz.
set role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','a1111111-1111-4111-8111-111111111111',false);
do $wrong_answer_actor$
begin
  begin
    perform public.save_couple_quiz_answer(
      (select id from public.couple_quizzes where title_envelope->>'ciphertext'='ZZZZZZZZZZZZZZZZZZZZZZ' limit 1),
      '{"version":1,"algorithm":"AES-GCM-256","epoch":1,"key_id":"b6666666-6666-4666-8666-666666666666","iv":"CCCCCCCCCCCCCCCC","ciphertext":"CCCCCCCCCCCCCCCCCCCCCC"}',
      '{"version":1,"algorithm":"AES-GCM-256","epoch":1,"key_id":"b6666666-6666-4666-8666-666666666666","sender_id":"a1111111-1111-4111-8111-111111111111","recipient_id":"a1111111-1111-4111-8111-111111111111","payload":{"version":1,"algorithm":"AES-GCM-256","iv":"DDDDDDDDDDDDDDDD","ciphertext":"DDDDDDDDDDDDDDDDDDDDDD"}}'
    );
    raise exception 'quiz_creator_submitted_recipient_answer';
  exception when insufficient_privilege then
    null;
  end;
end
$wrong_answer_actor$;
reset role;

-- A third party outside the couple cannot submit an answer for this quiz.
set role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','a3333333-3333-4333-8333-333333333333',false);
do $outsider_answer_actor$
begin
  begin
    perform public.save_couple_quiz_answer(
      (select id from public.couple_quizzes where title_envelope->>'ciphertext'='ZZZZZZZZZZZZZZZZZZZZZZ' limit 1),
      '{"version":1,"algorithm":"AES-GCM-256","epoch":1,"key_id":"b6666666-6666-4666-8666-666666666666","iv":"CCCCCCCCCCCCCCCC","ciphertext":"CCCCCCCCCCCCCCCCCCCCCC"}',
      '{"version":1,"algorithm":"AES-GCM-256","epoch":1,"key_id":"b6666666-6666-4666-8666-666666666666","sender_id":"a3333333-3333-4333-8333-333333333333","recipient_id":"a3333333-3333-4333-8333-333333333333","payload":{"version":1,"algorithm":"AES-GCM-256","iv":"DDDDDDDDDDDDDDDD","ciphertext":"DDDDDDDDDDDDDDDDDDDDDD"}}'
    );
    raise exception 'third_party_submitted_quiz_answer';
  exception when insufficient_privilege then
    null;
  end;
end
$outsider_answer_actor$;
reset role;

-- A response envelope from an older/different epoch cannot be saved.
set role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','a2222222-2222-4222-8222-222222222222',false);
do $stale_answer_epoch$
begin
  begin
    perform public.save_couple_quiz_answer(
      (select id from public.couple_quizzes where title_envelope->>'ciphertext'='ZZZZZZZZZZZZZZZZZZZZZZ' limit 1),
      '{"version":1,"algorithm":"AES-GCM-256","epoch":2,"key_id":"b6666666-6666-4666-8666-666666666666","iv":"CCCCCCCCCCCCCCCC","ciphertext":"CCCCCCCCCCCCCCCCCCCCCC"}',
      '{"version":1,"algorithm":"AES-GCM-256","epoch":2,"key_id":"b6666666-6666-4666-8666-666666666666","sender_id":"a2222222-2222-4222-8222-222222222222","recipient_id":"a2222222-2222-4222-8222-222222222222","payload":{"version":1,"algorithm":"AES-GCM-256","iv":"DDDDDDDDDDDDDDDD","ciphertext":"DDDDDDDDDDDDDDDDDDDDDD"}}'
    );
    raise exception 'stale_answer_epoch_accepted';
  exception when check_violation then
    null;
  end;
end
$stale_answer_epoch$;
reset role;

-- The recipient saves only ciphertext plus a key envelope addressed to them.
set role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','a2222222-2222-4222-8222-222222222222',false);
select public.save_couple_quiz_answer(
  (select id from public.couple_quizzes where title_envelope->>'ciphertext'='ZZZZZZZZZZZZZZZZZZZZZZ' limit 1),
  '{"version":1,"algorithm":"AES-GCM-256","epoch":1,"key_id":"b6666666-6666-4666-8666-666666666666","iv":"CCCCCCCCCCCCCCCC","ciphertext":"CCCCCCCCCCCCCCCCCCCCCC"}'::jsonb,
  '{"version":1,"algorithm":"AES-GCM-256","epoch":1,"key_id":"b6666666-6666-4666-8666-666666666666","sender_id":"a2222222-2222-4222-8222-222222222222","recipient_id":"a2222222-2222-4222-8222-222222222222","payload":{"version":1,"algorithm":"AES-GCM-256","iv":"DDDDDDDDDDDDDDDD","ciphertext":"DDDDDDDDDDDDDDDDDDDDDD"}}'::jsonb
);
reset role;

do $private_answer$
begin
  if not exists (
    select 1 from public.couple_quiz_answers
    where quiz_id = (select id from public.couple_quizzes where title_envelope->>'ciphertext'='ZZZZZZZZZZZZZZZZZZZZZZ' limit 1)
      and responder_id = 'a2222222-2222-4222-8222-222222222222'
      and answers is null and shared_at is null
      and answers_envelope->>'key_id' = 'b6666666-6666-4666-8666-666666666666'
  ) then
    raise exception 'private_answer_ciphertext_not_saved';
  end if;
  if not exists (
    select 1 from public.couple_quiz_answer_key_envelopes
    where quiz_id = (select id from public.couple_quizzes where title_envelope->>'ciphertext'='ZZZZZZZZZZZZZZZZZZZZZZ' limit 1) and envelope_type='respondent'
      and recipient_user_id='a2222222-2222-4222-8222-222222222222'
  ) then
    raise exception 'respondent_key_envelope_not_saved';
  end if;
  if exists (
    select 1 from public.couple_quiz_answer_key_envelopes
    where quiz_id = (select id from public.couple_quizzes where title_envelope->>'ciphertext'='ZZZZZZZZZZZZZZZZZZZZZZ' limit 1) and envelope_type='creator'
  ) then
    raise exception 'creator_key_envelope_created_without_sharing';
  end if;
end
$private_answer$;

-- A rotating epoch cannot accept answer updates either.
update public.couple_crypto_state set status='rotation_required'
where couple_id='a4444444-4444-4444-8444-444444444444';
set role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','a2222222-2222-4222-8222-222222222222',false);
do $pending_save$
begin
  begin
    perform public.save_couple_quiz_answer(
      (select id from public.couple_quizzes where title_envelope->>'ciphertext'='ZZZZZZZZZZZZZZZZZZZZZZ' limit 1),
      '{"version":1,"algorithm":"AES-GCM-256","epoch":1,"key_id":"b7777777-7777-4777-8777-777777777777","iv":"CCCCCCCCCCCCCCCC","ciphertext":"CCCCCCCCCCCCCCCCCCCCCC"}',
      '{"version":1,"algorithm":"AES-GCM-256","epoch":1,"key_id":"b7777777-7777-4777-8777-777777777777","sender_id":"a2222222-2222-4222-8222-222222222222","recipient_id":"a2222222-2222-4222-8222-222222222222","payload":{"version":1,"algorithm":"AES-GCM-256","iv":"DDDDDDDDDDDDDDDD","ciphertext":"DDDDDDDDDDDDDDDDDDDDDD"}}'
    );
    raise exception 'pending_epoch_saved_answer';
  exception when check_violation then
    null;
  end;
end
$pending_save$;
reset role;
update public.couple_crypto_state set status='keys_ready'
where couple_id='a4444444-4444-4444-8444-444444444444';

-- Simulate an already-shared answer; editing must atomically revoke the creator envelope.
update public.couple_quiz_answers set shared_at=pg_catalog.now()
where quiz_id=(select id from public.couple_quizzes where title_envelope->>'ciphertext'='ZZZZZZZZZZZZZZZZZZZZZZ' limit 1);
update public.couple_quizzes set answers_shared_at=pg_catalog.now()
where id=(select id from public.couple_quizzes where title_envelope->>'ciphertext'='ZZZZZZZZZZZZZZZZZZZZZZ' limit 1);
insert into public.couple_quiz_answer_key_envelopes(
 quiz_id,couple_id,responder_id,recipient_user_id,envelope_type,crypto_epoch,key_id,envelope
) values (
 (select id from public.couple_quizzes where title_envelope->>'ciphertext'='ZZZZZZZZZZZZZZZZZZZZZZ' limit 1),'a4444444-4444-4444-8444-444444444444',
 'a2222222-2222-4222-8222-222222222222','a1111111-1111-4111-8111-111111111111',
 'creator',1,'b6666666-6666-4666-8666-666666666666',
 '{"version":1,"algorithm":"AES-GCM-256","epoch":1,"key_id":"b6666666-6666-4666-8666-666666666666","sender_id":"a2222222-2222-4222-8222-222222222222","recipient_id":"a1111111-1111-4111-8111-111111111111","payload":{"version":1,"algorithm":"AES-GCM-256","iv":"EEEEEEEEEEEEEEEE","ciphertext":"EEEEEEEEEEEEEEEEEEEEEE"}}'
);

-- Save a new version with a new key ID.
set role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','a2222222-2222-4222-8222-222222222222',false);
select public.save_couple_quiz_answer(
  (select id from public.couple_quizzes where title_envelope->>'ciphertext'='ZZZZZZZZZZZZZZZZZZZZZZ' limit 1),
  '{"version":1,"algorithm":"AES-GCM-256","epoch":1,"key_id":"c6666666-6666-4666-8666-666666666666","iv":"FFFFFFFFFFFFFFFF","ciphertext":"FFFFFFFFFFFFFFFFFFFFFF"}'::jsonb,
  '{"version":1,"algorithm":"AES-GCM-256","epoch":1,"key_id":"c6666666-6666-4666-8666-666666666666","sender_id":"a2222222-2222-4222-8222-222222222222","recipient_id":"a2222222-2222-4222-8222-222222222222","payload":{"version":1,"algorithm":"AES-GCM-256","iv":"GGGGGGGGGGGGGGGG","ciphertext":"GGGGGGGGGGGGGGGGGGGGGG"}}'::jsonb
);
reset role;

do $answer_edit$
begin
  if not exists (
    select 1 from public.couple_quiz_answers
    where quiz_id=(select id from public.couple_quizzes where title_envelope->>'ciphertext'='ZZZZZZZZZZZZZZZZZZZZZZ' limit 1) and answers is null and shared_at is null
      and answers_envelope->>'key_id'='c6666666-6666-4666-8666-666666666666'
  ) then raise exception 'edited_answer_not_replaced'; end if;
  if exists (
    select 1 from public.couple_quizzes
    where id=(select id from public.couple_quizzes where title_envelope->>'ciphertext'='ZZZZZZZZZZZZZZZZZZZZZZ' limit 1) and answers_shared_at is not null
  ) then raise exception 'editing_did_not_clear_quiz_share_marker'; end if;
  if exists (
    select 1 from public.couple_quiz_answer_key_envelopes
    where quiz_id=(select id from public.couple_quizzes where title_envelope->>'ciphertext'='ZZZZZZZZZZZZZZZZZZZZZZ' limit 1) and envelope_type='creator'
  ) then raise exception 'editing_did_not_revoke_creator_key'; end if;
  if (select count(*) from public.couple_quiz_answer_key_envelopes
      where quiz_id=(select id from public.couple_quizzes where title_envelope->>'ciphertext'='ZZZZZZZZZZZZZZZZZZZZZZ' limit 1)) <> 1 then
    raise exception 'editing_did_not_preserve_single_respondent_key';
  end if;
end
$answer_edit$;

-- A malformed replacement must roll back without destroying the previous valid key.
set role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','a2222222-2222-4222-8222-222222222222',false);
do $atomic_failure$
begin
  begin
    perform public.save_couple_quiz_answer(
      (select id from public.couple_quizzes where title_envelope->>'ciphertext'='ZZZZZZZZZZZZZZZZZZZZZZ' limit 1),
      '{"version":1,"algorithm":"AES-GCM-256","epoch":1,"key_id":"d6666666-6666-4666-8666-666666666666","iv":"HHHHHHHHHHHHHHHH","ciphertext":"HHHHHHHHHHHHHHHHHHHHHH"}',
      '{"version":1,"algorithm":"AES-GCM-256","epoch":1,"key_id":"d6666666-6666-4666-8666-666666666666","sender_id":"a2222222-2222-4222-8222-222222222222","recipient_id":"a1111111-1111-4111-8111-111111111111","payload":{"version":1,"algorithm":"AES-GCM-256","iv":"IIIIIIIIIIIIIIII","ciphertext":"IIIIIIIIIIIIIIIIIIIIII"}}'
    );
    raise exception 'invalid_respondent_key_envelope_accepted';
  exception when check_violation then
    null;
  end;
end
$atomic_failure$;
reset role;

do $atomic_preserved$
begin
  if not exists (
    select 1 from public.couple_quiz_answers
    where quiz_id=(select id from public.couple_quizzes where title_envelope->>'ciphertext'='ZZZZZZZZZZZZZZZZZZZZZZ' limit 1)
      and answers_envelope->>'key_id'='c6666666-6666-4666-8666-666666666666'
  ) then raise exception 'failed_save_destroyed_previous_answer'; end if;
  if not exists (
    select 1 from public.couple_quiz_answer_key_envelopes
    where quiz_id=(select id from public.couple_quizzes where title_envelope->>'ciphertext'='ZZZZZZZZZZZZZZZZZZZZZZ' limit 1) and envelope_type='respondent'
      and key_id='c6666666-6666-4666-8666-666666666666'
  ) then raise exception 'failed_save_destroyed_previous_key_envelope'; end if;
end
$atomic_preserved$;

select 'RPCs de criação cifrada e gravação privada de respostas aprovadas.' as resultado;

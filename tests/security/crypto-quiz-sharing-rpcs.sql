-- TDD integration tests for atomic quiz-answer sharing and revocation.
-- Requires encrypted quiz creation/save RPC tests in the same disposable DB.
\set ON_ERROR_STOP on

-- A quiz without an answer cannot be shared.
set role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','a1111111-1111-4111-8111-111111111111',false);
select public.create_couple_quiz_encrypted(
  'b8888888-8888-4888-8888-888888888888',
  'a4444444-4444-4444-8444-444444444444',
  'a2222222-2222-4222-8222-222222222222',1,
  '{"version":1,"algorithm":"AES-GCM-256","epoch":1,"iv":"AAAAAAAAAAAAAAAA","ciphertext":"XXXXXXXXXXXXXXXXXXXXXX"}',
  '{"version":1,"algorithm":"AES-GCM-256","epoch":1,"iv":"BBBBBBBBBBBBBBBB","ciphertext":"WWWWWWWWWWWWWWWWWWWWWW"}'
);
reset role;

set role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','a2222222-2222-4222-8222-222222222222',false);
do $share_without_answer$
begin
  begin
    perform public.share_couple_quiz_answer(
      'b8888888-8888-4888-8888-888888888888',
      '{"version":1,"algorithm":"AES-GCM-256","epoch":1,"key_id":"a6666666-6666-4666-8666-666666666666","sender_id":"a2222222-2222-4222-8222-222222222222","recipient_id":"a1111111-1111-4111-8111-111111111111","payload":{"version":1,"algorithm":"AES-GCM-256","iv":"HHHHHHHHHHHHHHHH","ciphertext":"HHHHHHHHHHHHHHHHHHHHHH"}}'
    );
    raise exception 'quiz_without_answer_was_shared';
  exception when no_data_found then
    null;
  end;
end
$share_without_answer$;
reset role;

do $share_without_answer_unchanged$
begin
  if exists (
    select 1 from public.couple_quizzes
    where id='b8888888-8888-4888-8888-888888888888'
      and answers_shared_at is not null
  ) then raise exception 'empty_quiz_share_marker_changed'; end if;
  if exists (
    select 1 from public.couple_quiz_answer_key_envelopes
    where quiz_id='b8888888-8888-4888-8888-888888888888'
  ) then raise exception 'empty_quiz_created_key_envelope'; end if;
end
$share_without_answer_unchanged$;

-- Invalid creator envelope must not expose an answer or update share markers.
set role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','a2222222-2222-4222-8222-222222222222',false);
do $invalid_share$
begin
  begin
    perform public.share_couple_quiz_answer(
      (select id from public.couple_quizzes where title_envelope->>'ciphertext'='ZZZZZZZZZZZZZZZZZZZZZZ' limit 1),
      '{"version":1,"algorithm":"AES-GCM-256","epoch":1,"key_id":"c6666666-6666-4666-8666-666666666666","sender_id":"a2222222-2222-4222-8222-222222222222","recipient_id":"a3333333-3333-4333-8333-333333333333","payload":{"version":1,"algorithm":"AES-GCM-256","iv":"HHHHHHHHHHHHHHHH","ciphertext":"HHHHHHHHHHHHHHHHHHHHHH"}}'
    );
    raise exception 'invalid_creator_key_envelope_accepted';
  exception when check_violation then
    null;
  end;
end
$invalid_share$;
reset role;

do $invalid_share_unchanged$
begin
  if exists (
    select 1 from public.couple_quiz_answers
    where quiz_id=(select id from public.couple_quizzes where title_envelope->>'ciphertext'='ZZZZZZZZZZZZZZZZZZZZZZ' limit 1)
      and shared_at is not null
  ) then raise exception 'invalid_share_changed_answer_marker'; end if;
  if exists (
    select 1 from public.couple_quizzes
    where title_envelope->>'ciphertext'='ZZZZZZZZZZZZZZZZZZZZZZ'
      and answers_shared_at is not null
  ) then raise exception 'invalid_share_changed_quiz_marker'; end if;
  if exists (
    select 1 from public.couple_quiz_answer_key_envelopes
    where quiz_id=(select id from public.couple_quizzes where title_envelope->>'ciphertext'='ZZZZZZZZZZZZZZZZZZZZZZ' limit 1)
      and envelope_type='creator'
  ) then raise exception 'invalid_share_inserted_creator_envelope'; end if;
end
$invalid_share_unchanged$;

-- A creator cannot share the respondent's answer on their behalf.
set role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','a1111111-1111-4111-8111-111111111111',false);
do $wrong_share_actor$
begin
  begin
    perform public.share_couple_quiz_answer(
      (select id from public.couple_quizzes where title_envelope->>'ciphertext'='ZZZZZZZZZZZZZZZZZZZZZZ' limit 1),
      '{"version":1,"algorithm":"AES-GCM-256","epoch":1,"key_id":"c6666666-6666-4666-8666-666666666666","sender_id":"a2222222-2222-4222-8222-222222222222","recipient_id":"a1111111-1111-4111-8111-111111111111","payload":{"version":1,"algorithm":"AES-GCM-256","iv":"HHHHHHHHHHHHHHHH","ciphertext":"HHHHHHHHHHHHHHHHHHHHHH"}}'
    );
    raise exception 'creator_shared_answer_without_respondent_consent';
  exception when insufficient_privilege then
    null;
  end;
end
$wrong_share_actor$;
reset role;

-- A pending/rotating epoch cannot create a new creator envelope.
update public.couple_crypto_state set status='rotation_required'
where couple_id='a4444444-4444-4444-8444-444444444444';
set role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','a2222222-2222-4222-8222-222222222222',false);
do $pending_share$
begin
  begin
    perform public.share_couple_quiz_answer(
      (select id from public.couple_quizzes where title_envelope->>'ciphertext'='ZZZZZZZZZZZZZZZZZZZZZZ' limit 1),
      '{"version":1,"algorithm":"AES-GCM-256","epoch":1,"key_id":"c6666666-6666-4666-8666-666666666666","sender_id":"a2222222-2222-4222-8222-222222222222","recipient_id":"a1111111-1111-4111-8111-111111111111","payload":{"version":1,"algorithm":"AES-GCM-256","iv":"HHHHHHHHHHHHHHHH","ciphertext":"HHHHHHHHHHHHHHHHHHHHHH"}}'
    );
    raise exception 'share_allowed_during_rotation';
  exception when check_violation then
    null;
  end;
end
$pending_share$;
reset role;
update public.couple_crypto_state set status='keys_ready'
where couple_id='a4444444-4444-4444-8444-444444444444';

-- Valid share creates the creator envelope and both markers atomically.
set role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','a2222222-2222-4222-8222-222222222222',false);
select public.share_couple_quiz_answer(
  (select id from public.couple_quizzes where title_envelope->>'ciphertext'='ZZZZZZZZZZZZZZZZZZZZZZ' limit 1),
  '{"version":1,"algorithm":"AES-GCM-256","epoch":1,"key_id":"c6666666-6666-4666-8666-666666666666","sender_id":"a2222222-2222-4222-8222-222222222222","recipient_id":"a1111111-1111-4111-8111-111111111111","payload":{"version":1,"algorithm":"AES-GCM-256","iv":"HHHHHHHHHHHHHHHH","ciphertext":"HHHHHHHHHHHHHHHHHHHHHH"}}'
);
reset role;

do $shared_state$
begin
  if not exists (
    select 1 from public.couple_quiz_answers
    where quiz_id=(select id from public.couple_quizzes where title_envelope->>'ciphertext'='ZZZZZZZZZZZZZZZZZZZZZZ' limit 1)
      and shared_at is not null
  ) then raise exception 'answer_share_marker_missing'; end if;
  if not exists (
    select 1 from public.couple_quizzes
    where title_envelope->>'ciphertext'='ZZZZZZZZZZZZZZZZZZZZZZ'
      and answers_shared_at is not null
  ) then raise exception 'quiz_share_marker_missing'; end if;
  if not exists (
    select 1 from public.couple_quiz_answer_key_envelopes
    where quiz_id=(select id from public.couple_quizzes where title_envelope->>'ciphertext'='ZZZZZZZZZZZZZZZZZZZZZZ' limit 1)
      and envelope_type='creator' and recipient_user_id='a1111111-1111-4111-8111-111111111111'
      and key_id='c6666666-6666-4666-8666-666666666666'
  ) then raise exception 'creator_key_envelope_missing'; end if;
end
$shared_state$;

-- Only the creator can read the creator envelope after explicit share.
set role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','a1111111-1111-4111-8111-111111111111',false);
do $creator_can_read$
begin
  if (select count(*) from public.couple_quiz_answer_key_envelopes
      where quiz_id=(select id from public.couple_quizzes where title_envelope->>'ciphertext'='ZZZZZZZZZZZZZZZZZZZZZZ' limit 1)
        and envelope_type='creator') <> 1 then
    raise exception 'creator_cannot_read_shared_key_envelope';
  end if;
end
$creator_can_read$;
reset role;

-- Wrong actor cannot revoke another participant's share.
set role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','a1111111-1111-4111-8111-111111111111',false);
do $wrong_revoke_actor$
begin
  begin
    perform public.revoke_couple_quiz_answer_share(
      (select id from public.couple_quizzes where title_envelope->>'ciphertext'='ZZZZZZZZZZZZZZZZZZZZZZ' limit 1)
    );
    raise exception 'creator_revoked_share_as_respondent';
  exception when insufficient_privilege then
    null;
  end;
end
$wrong_revoke_actor$;
reset role;

-- Revocation is allowed during rotation and removes only the creator envelope.
update public.couple_crypto_state set status='rotation_required'
where couple_id='a4444444-4444-4444-8444-444444444444';
set role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','a2222222-2222-4222-8222-222222222222',false);
select public.revoke_couple_quiz_answer_share(
  (select id from public.couple_quizzes where title_envelope->>'ciphertext'='ZZZZZZZZZZZZZZZZZZZZZZ' limit 1)
);
reset role;
update public.couple_crypto_state set status='keys_ready'
where couple_id='a4444444-4444-4444-8444-444444444444';

do $revoked_state$
begin
  if exists (
    select 1 from public.couple_quiz_answers
    where quiz_id=(select id from public.couple_quizzes where title_envelope->>'ciphertext'='ZZZZZZZZZZZZZZZZZZZZZZ' limit 1)
      and shared_at is not null
  ) then raise exception 'answer_share_marker_not_cleared'; end if;
  if exists (
    select 1 from public.couple_quizzes
    where title_envelope->>'ciphertext'='ZZZZZZZZZZZZZZZZZZZZZZ'
      and answers_shared_at is not null
  ) then raise exception 'quiz_share_marker_not_cleared'; end if;
  if exists (
    select 1 from public.couple_quiz_answer_key_envelopes
    where quiz_id=(select id from public.couple_quizzes where title_envelope->>'ciphertext'='ZZZZZZZZZZZZZZZZZZZZZZ' limit 1)
      and envelope_type='creator'
  ) then raise exception 'creator_key_envelope_not_deleted'; end if;
  if not exists (
    select 1 from public.couple_quiz_answer_key_envelopes
    where quiz_id=(select id from public.couple_quizzes where title_envelope->>'ciphertext'='ZZZZZZZZZZZZZZZZZZZZZZ' limit 1)
      and envelope_type='respondent'
      and recipient_user_id='a2222222-2222-4222-8222-222222222222'
  ) then raise exception 'respondent_key_envelope_deleted_on_revoke'; end if;
end
$revoked_state$;

-- Revocation is idempotent; the respondent retains their own key.
set role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','a2222222-2222-4222-8222-222222222222',false);
select public.revoke_couple_quiz_answer_share(
  (select id from public.couple_quizzes where title_envelope->>'ciphertext'='ZZZZZZZZZZZZZZZZZZZZZZ' limit 1)
);
reset role;

-- Creator loses access immediately after revocation.
set role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','a1111111-1111-4111-8111-111111111111',false);
do $creator_after_revoke$
begin
  if (select count(*) from public.couple_quiz_answer_key_envelopes
      where quiz_id=(select id from public.couple_quizzes where title_envelope->>'ciphertext'='ZZZZZZZZZZZZZZZZZZZZZZ' limit 1)) <> 0 then
    raise exception 'creator_can_read_key_after_revoke';
  end if;
end
$creator_after_revoke$;
reset role;

select 'Compartilhamento e revogacao atomicos dos quizzes aprovados.' as resultado;

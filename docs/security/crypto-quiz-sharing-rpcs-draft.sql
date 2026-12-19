-- RASCUNHO: NAO APLICAR EM PRODUCAO.
-- Compartilhamento e revogacao atomicos de respostas de quiz E2E.
-- Exige crypto-quiz-encryption-draft.sql e crypto-quiz-encrypted-rpcs-draft.sql.

create or replace function public.share_couple_quiz_answer(
  p_quiz_id uuid,
  p_creator_key_envelope jsonb
)
returns void
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_actor uuid := (select auth.uid());
  v_couple_id uuid;
  v_quiz public.couple_quizzes%rowtype;
  v_state public.couple_crypto_state%rowtype;
  v_epoch_status text;
  v_answer public.couple_quiz_answers%rowtype;
  v_key_id uuid;
begin
  if v_actor is null or p_quiz_id is null then
    raise exception 'authentication_required' using errcode = '42501';
  end if;

  select q.couple_id into v_couple_id
  from public.couple_quizzes q
  where q.id = p_quiz_id;
  if not found then
    raise exception 'quiz_not_found' using errcode = 'P0002';
  end if;

  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(v_couple_id::text,0)
  );

  perform 1
  from public.couples c
  where c.id = v_couple_id and c.status = 'active'
  for update;
  if not found then
    raise exception 'active_couple_required' using errcode = '42501';
  end if;

  select s.* into v_state
  from public.couple_crypto_state s
  where s.couple_id = v_couple_id
  for update;
  if not found then
    raise exception 'couple_crypto_state_missing' using errcode = '23514';
  end if;

  select q.* into v_quiz
  from public.couple_quizzes q
  where q.id = p_quiz_id and q.couple_id = v_couple_id
  for update;
  if not found or v_quiz.recipient_id is distinct from v_actor then
    raise exception 'quiz_recipient_required' using errcode = '42501';
  end if;

  if v_quiz.title is not null or v_quiz.questions is not null
     or v_quiz.title_envelope is null or v_quiz.questions_envelope is null
     or v_quiz.crypto_epoch is null then
    raise exception 'encrypted_quiz_required' using errcode = '23514';
  end if;

  select e.status into v_epoch_status
  from public.couple_crypto_epochs e
  where e.couple_id = v_couple_id and e.epoch = v_quiz.crypto_epoch;
  if not found then
    raise exception 'quiz_crypto_epoch_missing' using errcode = '23514';
  end if;

  if v_state.status is distinct from 'keys_ready'
     or v_state.current_epoch is distinct from v_quiz.crypto_epoch
     or v_epoch_status is distinct from 'active' then
    raise exception 'quiz_crypto_epoch_not_writable' using errcode = '23514';
  end if;

  if not exists (
    select 1
    from public.couple_members cm
    join public.couple_crypto_epoch_members em
      on em.couple_id = cm.couple_id
     and em.user_id = cm.user_id
     and em.epoch = v_quiz.crypto_epoch
     and em.member_joined_at = cm.joined_at
    where cm.couple_id = v_couple_id
      and cm.user_id = v_actor
      and cm.revoked_at is null
  ) or not exists (
    select 1
    from public.couple_members cm
    join public.couple_crypto_epoch_members em
      on em.couple_id = cm.couple_id
     and em.user_id = cm.user_id
     and em.epoch = v_quiz.crypto_epoch
     and em.member_joined_at = cm.joined_at
    where cm.couple_id = v_couple_id
      and cm.user_id = v_quiz.created_by
      and cm.revoked_at is null
  ) then
    raise exception 'quiz_share_membership_snapshot_mismatch' using errcode = '42501';
  end if;

  select a.* into v_answer
  from public.couple_quiz_answers a
  where a.quiz_id = p_quiz_id and a.couple_id = v_couple_id
  for update;
  if not found then
    raise exception 'quiz_answer_not_found' using errcode = 'P0002';
  end if;

  if v_answer.responder_id is distinct from v_actor
     or v_answer.answers is not null
     or v_answer.answers_envelope is null
     or v_answer.crypto_epoch is distinct from v_quiz.crypto_epoch then
    raise exception 'quiz_answer_not_shareable' using errcode = '23514';
  end if;

  v_key_id := (v_answer.answers_envelope->>'key_id')::uuid;
  if not private.cc_is_valid_quiz_key_envelope(
    p_creator_key_envelope,v_quiz.crypto_epoch,v_key_id,v_actor,v_quiz.created_by
  ) then
    raise exception 'creator_key_envelope_invalid' using errcode = '23514';
  end if;

  insert into public.couple_quiz_answer_key_envelopes(
    quiz_id,couple_id,responder_id,recipient_user_id,envelope_type,
    crypto_epoch,key_id,envelope
  ) values (
    p_quiz_id,v_couple_id,v_actor,v_quiz.created_by,'creator',
    v_quiz.crypto_epoch,v_key_id,p_creator_key_envelope
  )
  on conflict (quiz_id,envelope_type,recipient_user_id)
  do update set
    couple_id = excluded.couple_id,
    responder_id = excluded.responder_id,
    crypto_epoch = excluded.crypto_epoch,
    key_id = excluded.key_id,
    envelope = excluded.envelope;

  update public.couple_quiz_answers
  set shared_at = pg_catalog.now()
  where quiz_id = p_quiz_id and couple_id = v_couple_id;

  update public.couple_quizzes
  set answers_shared_at = pg_catalog.now()
  where id = p_quiz_id and couple_id = v_couple_id;
end;
$function$;

create or replace function public.revoke_couple_quiz_answer_share(
  p_quiz_id uuid
)
returns void
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_actor uuid := (select auth.uid());
  v_couple_id uuid;
  v_quiz public.couple_quizzes%rowtype;
  v_answer public.couple_quiz_answers%rowtype;
  v_has_answer boolean := false;
begin
  if v_actor is null or p_quiz_id is null then
    raise exception 'authentication_required' using errcode = '42501';
  end if;

  select q.couple_id into v_couple_id
  from public.couple_quizzes q
  where q.id = p_quiz_id;
  if not found then
    raise exception 'quiz_not_found' using errcode = 'P0002';
  end if;

  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(v_couple_id::text,0)
  );

  perform 1
  from public.couples c
  where c.id = v_couple_id
  for update;
  if not found then
    raise exception 'couple_not_found' using errcode = 'P0002';
  end if;

  select q.* into v_quiz
  from public.couple_quizzes q
  where q.id = p_quiz_id and q.couple_id = v_couple_id
  for update;
  if not found or v_quiz.recipient_id is distinct from v_actor then
    raise exception 'quiz_recipient_required' using errcode = '42501';
  end if;

  if v_quiz.title is not null or v_quiz.questions is not null
     or v_quiz.title_envelope is null or v_quiz.questions_envelope is null
     or v_quiz.crypto_epoch is null then
    raise exception 'encrypted_quiz_required' using errcode = '23514';
  end if;

  if not exists (
    select 1
    from public.couple_members cm
    join public.couple_crypto_epoch_members em
      on em.couple_id = cm.couple_id
     and em.user_id = cm.user_id
     and em.epoch = v_quiz.crypto_epoch
     and em.member_joined_at = cm.joined_at
    where cm.couple_id = v_couple_id
      and cm.user_id = v_actor
      and cm.revoked_at is null
  ) then
    raise exception 'quiz_responder_membership_required' using errcode = '42501';
  end if;

  select a.* into v_answer
  from public.couple_quiz_answers a
  where a.quiz_id = p_quiz_id and a.couple_id = v_couple_id
  for update;
  v_has_answer := found;

  if v_has_answer and v_answer.responder_id is distinct from v_actor then
    raise exception 'existing_quiz_answer_owner_mismatch' using errcode = '42501';
  end if;

  -- Idempotente: remove somente o envelope do criador e mantem a chave do respondente.
  delete from public.couple_quiz_answer_key_envelopes
  where quiz_id = p_quiz_id and envelope_type = 'creator';

  if v_has_answer then
    update public.couple_quiz_answers
    set shared_at = null
    where quiz_id = p_quiz_id and couple_id = v_couple_id;
  end if;

  update public.couple_quizzes
  set answers_shared_at = null
  where id = p_quiz_id and couple_id = v_couple_id;
end;
$function$;

revoke all on function public.share_couple_quiz_answer(uuid,jsonb)
  from public, anon, authenticated;
grant execute on function public.share_couple_quiz_answer(uuid,jsonb)
  to authenticated;

revoke all on function public.revoke_couple_quiz_answer_share(uuid)
  from public, anon, authenticated;
grant execute on function public.revoke_couple_quiz_answer_share(uuid)
  to authenticated;

comment on function public.share_couple_quiz_answer(uuid,jsonb) is
  'Rascunho E2E: compartilha a chave da resposta com o criador somente por consentimento explicito do respondente.';
comment on function public.revoke_couple_quiz_answer_share(uuid) is
  'Rascunho E2E: revoga atomicamente o envelope do criador e preserva a chave privada do respondente.';

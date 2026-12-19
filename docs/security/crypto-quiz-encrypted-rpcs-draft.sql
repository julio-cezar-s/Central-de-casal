-- RASCUNHO: NAO APLICAR EM PRODUCAO.
-- RPCs SECURITY DEFINER para criar quizzes cifrados e salvar respostas privadas.
-- Exige crypto-quiz-encryption-draft.sql no mesmo schema descartavel.
-- auth.uid() e a unica origem de identidade do ator; IDs do cliente nunca
-- substituem a identidade autenticada.

create or replace function private.cc_is_valid_quiz_content_envelope(
  p_envelope jsonb,
  p_epoch integer,
  p_max_ciphertext integer
)
returns boolean
language sql
immutable
set search_path = ''
as $function$
  select coalesce(
    pg_catalog.jsonb_typeof(p_envelope) = 'object'
    and (p_envelope - array['version','algorithm','epoch','iv','ciphertext']) = '{}'::jsonb
    and p_envelope ?& array['version','algorithm','epoch','iv','ciphertext']
    and p_envelope->>'version' = '1'
    and p_envelope->>'algorithm' = 'AES-GCM-256'
    and p_envelope->>'epoch' = p_epoch::text
    and pg_catalog.length(p_envelope->>'iv') = 16
    and pg_catalog.translate(p_envelope->>'iv','ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','') = ''
    and pg_catalog.length(p_envelope->>'ciphertext') between 22 and p_max_ciphertext
    and pg_catalog.translate(p_envelope->>'ciphertext','ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','') = '',
    false
  );
$function$;

create or replace function private.cc_is_valid_quiz_answer_envelope(
  p_envelope jsonb,
  p_epoch integer
)
returns boolean
language sql
immutable
set search_path = ''
as $function$
  select coalesce(
    pg_catalog.jsonb_typeof(p_envelope) = 'object'
    and (p_envelope - array['version','algorithm','epoch','key_id','iv','ciphertext']) = '{}'::jsonb
    and p_envelope ?& array['version','algorithm','epoch','key_id','iv','ciphertext']
    and p_envelope->>'version' = '1'
    and p_envelope->>'algorithm' = 'AES-GCM-256'
    and p_envelope->>'epoch' = p_epoch::text
    and p_envelope->>'key_id' ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$'
    and pg_catalog.length(p_envelope->>'iv') = 16
    and pg_catalog.translate(p_envelope->>'iv','ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','') = ''
    and pg_catalog.length(p_envelope->>'ciphertext') between 22 and 43700
    and pg_catalog.translate(p_envelope->>'ciphertext','ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','') = '',
    false
  );
$function$;

create or replace function private.cc_is_valid_quiz_key_envelope(
  p_envelope jsonb,
  p_epoch integer,
  p_key_id uuid,
  p_sender_id uuid,
  p_recipient_id uuid
)
returns boolean
language sql
immutable
set search_path = ''
as $function$
  select coalesce(
    pg_catalog.jsonb_typeof(p_envelope) = 'object'
    and (p_envelope - array['version','algorithm','epoch','key_id','sender_id','recipient_id','payload']) = '{}'::jsonb
    and p_envelope ?& array['version','algorithm','epoch','key_id','sender_id','recipient_id','payload']
    and p_envelope->>'version' = '1'
    and p_envelope->>'algorithm' = 'AES-GCM-256'
    and p_envelope->>'epoch' = p_epoch::text
    and p_envelope->>'key_id' = p_key_id::text
    and p_envelope->>'sender_id' = p_sender_id::text
    and p_envelope->>'recipient_id' = p_recipient_id::text
    and pg_catalog.jsonb_typeof(p_envelope->'payload') = 'object'
    and ((p_envelope->'payload') - array['version','algorithm','iv','ciphertext']) = '{}'::jsonb
    and (p_envelope->'payload') ?& array['version','algorithm','iv','ciphertext']
    and (p_envelope->'payload')->>'version' = '1'
    and (p_envelope->'payload')->>'algorithm' = 'AES-GCM-256'
    and pg_catalog.length((p_envelope->'payload')->>'iv') = 16
    and pg_catalog.translate((p_envelope->'payload')->>'iv','ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','') = ''
    and pg_catalog.length((p_envelope->'payload')->>'ciphertext') between 22 and 256
    and pg_catalog.translate((p_envelope->'payload')->>'ciphertext','ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','') = '',
    false
  );
$function$;

create or replace function public.create_couple_quiz_encrypted(
  p_quiz_id uuid,
  p_couple_id uuid,
  p_recipient_id uuid,
  p_crypto_epoch integer,
  p_title_envelope jsonb,
  p_questions_envelope jsonb
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_actor uuid := (select auth.uid());
  v_epoch_status text;
  v_state public.couple_crypto_state%rowtype;
  v_quiz_id uuid;
begin
  if v_actor is null then
    raise exception 'authentication_required' using errcode = '42501';
  end if;
  if p_quiz_id is null or p_couple_id is null or p_recipient_id is null
     or p_crypto_epoch is null or p_crypto_epoch < 1
     or p_recipient_id = v_actor then
    raise exception 'quiz_creation_arguments_invalid' using errcode = '22023';
  end if;

  if not private.cc_is_valid_quiz_content_envelope(p_title_envelope,p_crypto_epoch,1024)
     or not private.cc_is_valid_quiz_content_envelope(p_questions_envelope,p_crypto_epoch,349547) then
    raise exception 'quiz_content_envelope_invalid' using errcode = '22023';
  end if;

  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(p_couple_id::text,0)
  );

  perform 1
  from public.couples c
  where c.id = p_couple_id and c.status = 'active'
  for update;
  if not found then
    raise exception 'active_couple_required' using errcode = '42501';
  end if;

  select s.* into v_state
  from public.couple_crypto_state s
  where s.couple_id = p_couple_id
  for update;
  if not found then
    raise exception 'couple_crypto_state_missing' using errcode = '23514';
  end if;

  select e.status into v_epoch_status
  from public.couple_crypto_epochs e
  where e.couple_id = p_couple_id and e.epoch = p_crypto_epoch;
  if not found then
    raise exception 'quiz_crypto_epoch_missing' using errcode = '23514';
  end if;

  if v_state.status is distinct from 'keys_ready'
     or v_state.current_epoch is distinct from p_crypto_epoch
     or v_epoch_status is distinct from 'active' then
    raise exception 'quiz_crypto_epoch_not_writable' using errcode = '23514';
  end if;

  if not exists (
    select 1
    from public.couple_members cm
    join public.couple_crypto_epoch_members em
      on em.couple_id = cm.couple_id
     and em.user_id = cm.user_id
     and em.epoch = p_crypto_epoch
     and em.member_joined_at = cm.joined_at
    where cm.couple_id = p_couple_id
      and cm.user_id = v_actor
      and cm.revoked_at is null
  ) then
    raise exception 'quiz_creator_membership_required' using errcode = '42501';
  end if;

  if not exists (
    select 1
    from public.couple_members cm
    join public.couple_crypto_epoch_members em
      on em.couple_id = cm.couple_id
     and em.user_id = cm.user_id
     and em.epoch = p_crypto_epoch
     and em.member_joined_at = cm.joined_at
    where cm.couple_id = p_couple_id
      and cm.user_id = p_recipient_id
      and cm.revoked_at is null
  ) then
    raise exception 'quiz_recipient_membership_required' using errcode = '42501';
  end if;

  v_quiz_id := p_quiz_id;

  insert into public.couple_quizzes(
    id,couple_id,created_by,recipient_id,title,questions,crypto_epoch,
    title_envelope,questions_envelope
  ) values (
    v_quiz_id,p_couple_id,v_actor,p_recipient_id,null,null,p_crypto_epoch,
    p_title_envelope,p_questions_envelope
  );

  return v_quiz_id;
end;
$function$;

create or replace function public.save_couple_quiz_answer(
  p_quiz_id uuid,
  p_answers_envelope jsonb,
  p_respondent_key_envelope jsonb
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
  v_has_answer boolean := false;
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
  ) then
    raise exception 'quiz_responder_membership_required' using errcode = '42501';
  end if;

  if not private.cc_is_valid_quiz_answer_envelope(p_answers_envelope,v_quiz.crypto_epoch) then
    raise exception 'quiz_answer_envelope_invalid' using errcode = '23514';
  end if;

  v_key_id := (p_answers_envelope->>'key_id')::uuid;
  if not private.cc_is_valid_quiz_key_envelope(
    p_respondent_key_envelope,v_quiz.crypto_epoch,v_key_id,v_actor,v_actor
  ) then
    raise exception 'respondent_key_envelope_invalid' using errcode = '23514';
  end if;

  select a.* into v_answer
  from public.couple_quiz_answers a
  where a.quiz_id = p_quiz_id and a.couple_id = v_couple_id
  for update;
  v_has_answer := found;
  if v_has_answer and v_answer.responder_id is distinct from v_actor then
    raise exception 'existing_quiz_answer_owner_mismatch' using errcode = '42501';
  end if;

  -- Uma edição revoga o envelope antigo do criador e cria uma nova chave.
  delete from public.couple_quiz_answer_key_envelopes
  where quiz_id = p_quiz_id;

  if v_has_answer then
    update public.couple_quiz_answers
    set answers = null,
        answers_envelope = p_answers_envelope,
        crypto_epoch = v_quiz.crypto_epoch,
        shared_at = null
    where quiz_id = p_quiz_id and couple_id = v_couple_id;
  else
    insert into public.couple_quiz_answers(
      quiz_id,couple_id,responder_id,answers,answers_envelope,crypto_epoch,shared_at
    ) values (
      p_quiz_id,v_couple_id,v_actor,null,p_answers_envelope,v_quiz.crypto_epoch,null
    );
  end if;

  update public.couple_quizzes
  set answers_shared_at = null
  where id = p_quiz_id and couple_id = v_couple_id;

  insert into public.couple_quiz_answer_key_envelopes(
    quiz_id,couple_id,responder_id,recipient_user_id,envelope_type,
    crypto_epoch,key_id,envelope
  ) values (
    p_quiz_id,v_couple_id,v_actor,v_actor,'respondent',
    v_quiz.crypto_epoch,v_key_id,p_respondent_key_envelope
  );
end;
$function$;

revoke all on function private.cc_is_valid_quiz_content_envelope(jsonb,integer,integer)
  from public, anon, authenticated;
revoke all on function private.cc_is_valid_quiz_answer_envelope(jsonb,integer)
  from public, anon, authenticated;
revoke all on function private.cc_is_valid_quiz_key_envelope(jsonb,integer,uuid,uuid,uuid)
  from public, anon, authenticated;

revoke all on function public.create_couple_quiz_encrypted(uuid,uuid,uuid,integer,jsonb,jsonb)
  from public, anon, authenticated;
grant execute on function public.create_couple_quiz_encrypted(uuid,uuid,uuid,integer,jsonb,jsonb)
  to authenticated;

revoke all on function public.save_couple_quiz_answer(uuid,jsonb,jsonb)
  from public, anon, authenticated;
grant execute on function public.save_couple_quiz_answer(uuid,jsonb,jsonb)
  to authenticated;

comment on function public.create_couple_quiz_encrypted(uuid,uuid,uuid,integer,jsonb,jsonb) is
  'Rascunho E2E: cria quiz com titulo/perguntas cifrados, deriva criador de auth.uid() e exige membros/epoca ativa.';
comment on function public.save_couple_quiz_answer(uuid,jsonb,jsonb) is
  'Rascunho E2E: salva ciphertext e envelope privado do respondente atomicamente; edicao revoga chave do criador.';

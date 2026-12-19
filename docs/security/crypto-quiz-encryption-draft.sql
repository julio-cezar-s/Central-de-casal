-- RASCUNHO: NAO APLICAR EM PRODUCAO.
-- Adiciona envelopes E2E e isolamento RLS das chaves de resposta.
-- Exige crypto-epoch-schema-draft.sql e crypto-epoch-data-access-draft.sql.
-- Mantem colunas plaintext antigas durante a fase de migracao; este arquivo
-- NAO realiza cutover nem habilita novas escritas cifradas no cliente.
-- Nenhuma chave de conteudo ou plaintext e criada/retornada por este SQL.

alter table public.couple_quizzes
  add column title_envelope jsonb,
  add column questions_envelope jsonb;

alter table public.couple_quizzes
  add constraint couple_quizzes_title_envelope_valid
    check (
      title_envelope is null or (
        pg_catalog.jsonb_typeof(title_envelope) = 'object'
        and (title_envelope - array['version','algorithm','epoch','iv','ciphertext']) = '{}'::jsonb
        and title_envelope ?& array['version','algorithm','epoch','iv','ciphertext']
        and title_envelope->>'version' = '1'
        and title_envelope->>'algorithm' = 'AES-GCM-256'
        and title_envelope->>'epoch' = crypto_epoch::text
        and pg_catalog.length(title_envelope->>'iv') = 16
        and pg_catalog.translate(title_envelope->>'iv','ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','') = ''
        and pg_catalog.length(title_envelope->>'ciphertext') between 22 and 349547
        and pg_catalog.translate(title_envelope->>'ciphertext','ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','') = ''
      )
    ),
  add constraint couple_quizzes_questions_envelope_valid
    check (
      questions_envelope is null or (
        pg_catalog.jsonb_typeof(questions_envelope) = 'object'
        and (questions_envelope - array['version','algorithm','epoch','iv','ciphertext']) = '{}'::jsonb
        and questions_envelope ?& array['version','algorithm','epoch','iv','ciphertext']
        and questions_envelope->>'version' = '1'
        and questions_envelope->>'algorithm' = 'AES-GCM-256'
        and questions_envelope->>'epoch' = crypto_epoch::text
        and pg_catalog.length(questions_envelope->>'iv') = 16
        and pg_catalog.translate(questions_envelope->>'iv','ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','') = ''
        and pg_catalog.length(questions_envelope->>'ciphertext') between 22 and 349547
        and pg_catalog.translate(questions_envelope->>'ciphertext','ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','') = ''
      )
    ),
  add constraint couple_quizzes_envelopes_same_epoch
    check (
      (title_envelope is null and questions_envelope is null and crypto_epoch is null)
      or (
        title_envelope is not null and questions_envelope is not null
        and crypto_epoch is not null
        and title_envelope->>'epoch' = crypto_epoch::text
        and questions_envelope->>'epoch' = crypto_epoch::text
      )
    );

alter table public.couple_quiz_answers
  add column answers_envelope jsonb;

alter table public.couple_quiz_answers
  add constraint couple_quiz_answers_envelope_requires_epoch
    check (answers_envelope is null or crypto_epoch is not null),
  add constraint couple_quiz_answers_envelope_valid
    check (
      answers_envelope is null or (
        pg_catalog.jsonb_typeof(answers_envelope) = 'object'
        and (answers_envelope - array['version','algorithm','epoch','key_id','iv','ciphertext']) = '{}'::jsonb
        and answers_envelope ?& array['version','algorithm','epoch','key_id','iv','ciphertext']
        and answers_envelope->>'version' = '1'
        and answers_envelope->>'algorithm' = 'AES-GCM-256'
        and answers_envelope->>'epoch' = crypto_epoch::text
        and answers_envelope->>'key_id' ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$'
        and pg_catalog.length(answers_envelope->>'iv') = 16
        and pg_catalog.translate(answers_envelope->>'iv','ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','') = ''
        and pg_catalog.length(answers_envelope->>'ciphertext') between 22 and 43700
        and pg_catalog.translate(answers_envelope->>'ciphertext','ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','') = ''
      )
    );

-- Os campos E2E permanecem somente leitura para o cliente direto ate que
-- RPCs SECURITY DEFINER transacionais sejam adicionadas. O trigger e INVOKER:
-- em chamadas PostgREST current_user e authenticated; dentro da futura RPC,
-- current_user sera o proprietario confiavel da funcao (postgres).
create or replace function private.cc_guard_quiz_crypto_fields()
returns trigger
language plpgsql
set search_path = ''
as $function$
begin
  if (
    (tg_op = 'INSERT' and (
      new.crypto_epoch is not null or new.title_envelope is not null
      or new.questions_envelope is not null
    ))
    or
    (tg_op = 'UPDATE' and (
      new.crypto_epoch is distinct from old.crypto_epoch
      or new.title_envelope is distinct from old.title_envelope
      or new.questions_envelope is distinct from old.questions_envelope
    ))
  ) and current_user <> 'postgres' then
    raise exception 'quiz_crypto_fields_require_server_rpc' using errcode = '42501';
  end if;
  return new;
end;
$function$;

create trigger couple_quizzes_guard_crypto_fields
before insert or update on public.couple_quizzes
for each row execute function private.cc_guard_quiz_crypto_fields();

create or replace function private.cc_guard_quiz_answer_crypto_fields()
returns trigger
language plpgsql
set search_path = ''
as $function$
begin
  if (
    (tg_op = 'INSERT' and (
      new.crypto_epoch is not null or new.answers_envelope is not null
    ))
    or
    (tg_op = 'UPDATE' and (
      new.crypto_epoch is distinct from old.crypto_epoch
      or new.answers_envelope is distinct from old.answers_envelope
    ))
  ) and current_user <> 'postgres' then
    raise exception 'quiz_answer_crypto_fields_require_server_rpc' using errcode = '42501';
  end if;
  return new;
end;
$function$;

create trigger couple_quiz_answers_guard_crypto_fields
before insert or update on public.couple_quiz_answers
for each row execute function private.cc_guard_quiz_answer_crypto_fields();

revoke all on function private.cc_guard_quiz_crypto_fields() from public, anon, authenticated;
revoke all on function private.cc_guard_quiz_answer_crypto_fields() from public, anon, authenticated;

create table public.couple_quiz_answer_key_envelopes (
  quiz_id uuid not null,
  couple_id uuid not null,
  responder_id uuid not null references auth.users(id) on delete cascade,
  recipient_user_id uuid not null references auth.users(id) on delete cascade,
  envelope_type text not null check (envelope_type in ('respondent','creator')),
  crypto_epoch integer not null check (crypto_epoch > 0),
  key_id uuid not null,
  envelope jsonb not null,
  created_at timestamptz not null default pg_catalog.now(),
  primary key (quiz_id,envelope_type,recipient_user_id),
  foreign key (quiz_id,couple_id)
    references public.couple_quizzes(id,couple_id) on delete cascade,
  foreign key (couple_id,crypto_epoch)
    references public.couple_crypto_epochs(couple_id,epoch) on delete restrict,
  check (
    (envelope_type = 'respondent' and recipient_user_id = responder_id)
    or envelope_type = 'creator'
  ),
  check (
    pg_catalog.jsonb_typeof(envelope) = 'object'
    and (envelope - array['version','algorithm','epoch','key_id','sender_id','recipient_id','payload']) = '{}'::jsonb
    and envelope ?& array['version','algorithm','epoch','key_id','sender_id','recipient_id','payload']
    and envelope->>'version' = '1'
    and envelope->>'algorithm' = 'AES-GCM-256'
    and envelope->>'epoch' = crypto_epoch::text
    and envelope->>'key_id' = key_id::text
    and envelope->>'sender_id' = responder_id::text
    and envelope->>'recipient_id' = recipient_user_id::text
    and pg_catalog.jsonb_typeof(envelope->'payload') = 'object'
    and ((envelope->'payload') - array['version','algorithm','iv','ciphertext']) = '{}'::jsonb
    and (envelope->'payload') ?& array['version','algorithm','iv','ciphertext']
    and (envelope->'payload')->>'version' = '1'
    and (envelope->'payload')->>'algorithm' = 'AES-GCM-256'
    and pg_catalog.length((envelope->'payload')->>'iv') = 16
    and pg_catalog.translate((envelope->'payload')->>'iv','ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','') = ''
    and pg_catalog.length((envelope->'payload')->>'ciphertext') between 22 and 256
    and pg_catalog.translate((envelope->'payload')->>'ciphertext','ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','') = ''
  )
);

create index couple_quiz_answer_key_envelopes_recipient_idx
  on public.couple_quiz_answer_key_envelopes(recipient_user_id,quiz_id);

create or replace function private.cc_validate_quiz_answer_key_envelope()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_quiz public.couple_quizzes%rowtype;
  v_answer public.couple_quiz_answers%rowtype;
begin
  select q.* into v_quiz
  from public.couple_quizzes q
  where q.id = new.quiz_id and q.couple_id = new.couple_id;
  if not found then
    raise exception 'quiz_unavailable' using errcode = 'P0002';
  end if;

  select a.* into v_answer
  from public.couple_quiz_answers a
  where a.quiz_id = new.quiz_id and a.couple_id = new.couple_id;
  if not found then
    raise exception 'quiz_answer_unavailable' using errcode = 'P0002';
  end if;

  if new.responder_id <> v_quiz.recipient_id
     or new.responder_id <> v_answer.responder_id
     or new.crypto_epoch <> v_quiz.crypto_epoch
     or new.crypto_epoch <> v_answer.crypto_epoch
     or new.key_id is distinct from (v_answer.answers_envelope->>'key_id')::uuid then
    raise exception 'quiz_answer_key_envelope_mismatch' using errcode = '23514';
  end if;

  if new.envelope_type = 'respondent'
     and new.recipient_user_id <> new.responder_id then
    raise exception 'respondent_key_recipient_mismatch' using errcode = '23514';
  end if;

  if new.envelope_type = 'creator'
     and new.recipient_user_id <> v_quiz.created_by then
    raise exception 'creator_key_recipient_mismatch' using errcode = '23514';
  end if;

  return new;
end;
$function$;

create trigger couple_quiz_answer_key_envelopes_validate
before insert or update on public.couple_quiz_answer_key_envelopes
for each row execute function private.cc_validate_quiz_answer_key_envelope();

alter table public.couple_quiz_answer_key_envelopes enable row level security;

revoke all on table public.couple_quiz_answer_key_envelopes
  from public, anon, authenticated;
grant select on table public.couple_quiz_answer_key_envelopes to authenticated;

create policy couple_quiz_answer_key_envelopes_select_recipient
on public.couple_quiz_answer_key_envelopes
for select to authenticated
using (
  recipient_user_id = (select auth.uid())
  and (select private.cc_can_read_crypto_epoch(couple_id,crypto_epoch))
  and exists (
    select 1 from public.couple_quizzes q
    where q.id = couple_quiz_answer_key_envelopes.quiz_id
      and q.couple_id = couple_quiz_answer_key_envelopes.couple_id
      and q.crypto_epoch = couple_quiz_answer_key_envelopes.crypto_epoch
      and (
        (
          envelope_type = 'respondent'
          and recipient_user_id = responder_id
          and q.recipient_id = responder_id
        )
        or
        (
          envelope_type = 'creator'
          and recipient_user_id = q.created_by
          and exists (
            select 1 from public.couple_quiz_answers a
            where a.quiz_id = couple_quiz_answer_key_envelopes.quiz_id
              and a.couple_id = couple_quiz_answer_key_envelopes.couple_id
              and a.responder_id = couple_quiz_answer_key_envelopes.responder_id
              and a.crypto_epoch = couple_quiz_answer_key_envelopes.crypto_epoch
              and a.shared_at is not null
              and q.answers_shared_at is not null
          )
        )
      )
  )
);

comment on table public.couple_quiz_answer_key_envelopes is
  'Rascunho E2E: envelopes de chave de resposta separados por destinatario; leitura exclusiva do proprio destinatario e sujeita a epoca/compartilhamento.';
comment on column public.couple_quizzes.title_envelope is
  'Envelope AES-GCM do titulo do quiz; plaintext legado permanece durante migracao.';
comment on column public.couple_quizzes.questions_envelope is
  'Envelope AES-GCM das perguntas; plaintext legado permanece durante migracao.';
comment on column public.couple_quiz_answers.answers_envelope is
  'Envelope AES-GCM das respostas; plaintext legado permanece durante migracao.';

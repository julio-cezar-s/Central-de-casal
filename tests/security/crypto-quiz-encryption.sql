-- Testes do armazenamento de envelopes de respostas de quiz.
-- PostgreSQL 17 descartavel; setup e drafts aplicados pelo workflow.
\set ON_ERROR_STOP on

-- A estrutura nova deve existir, sem remover as colunas legadas nesta fase.
do $schema$
begin
  if not exists (
    select 1 from information_schema.columns
    where table_schema='public' and table_name='couple_quizzes'
      and column_name='title_envelope'
  ) then raise exception 'missing_couple_quizzes_title_envelope'; end if;
  if not exists (
    select 1 from information_schema.columns
    where table_schema='public' and table_name='couple_quizzes'
      and column_name='questions_envelope'
  ) then raise exception 'missing_couple_quizzes_questions_envelope'; end if;
  if not exists (
    select 1 from information_schema.columns
    where table_schema='public' and table_name='couple_quizzes'
      and column_name='crypto_epoch'
  ) then raise exception 'missing_couple_quizzes_crypto_epoch'; end if;
  if not exists (
    select 1 from information_schema.columns
    where table_schema='public' and table_name='couple_quiz_answers'
      and column_name='answers_envelope'
  ) then raise exception 'missing_couple_quiz_answers_envelope'; end if;
  if not exists (
    select 1 from information_schema.columns
    where table_schema='public' and table_name='couple_quiz_answers'
      and column_name='crypto_epoch'
  ) then raise exception 'missing_couple_quiz_answers_crypto_epoch'; end if;
  if pg_catalog.to_regclass('public.couple_quiz_answer_key_envelopes') is null then
    raise exception 'missing_couple_quiz_answer_key_envelopes_table';
  end if;
end
$schema$;

-- Dados ficticios independentes dos demais testes do workflow.
insert into auth.users(id) values
 ('a1111111-1111-4111-8111-111111111111'),
 ('a2222222-2222-4222-8222-222222222222'),
 ('a3333333-3333-4333-8333-333333333333');

insert into public.couples(id,created_by) values
 ('a4444444-4444-4444-8444-444444444444','a1111111-1111-4111-8111-111111111111');

insert into public.couple_members(couple_id,user_id,slot,member_role,joined_at)
values
 ('a4444444-4444-4444-8444-444444444444','a1111111-1111-4111-8111-111111111111',1,'owner','2026-12-01T00:00:00Z'),
 ('a4444444-4444-4444-8444-444444444444','a2222222-2222-4222-8222-222222222222',2,'member','2026-12-02T00:00:00Z');

insert into public.couple_crypto_epochs(couple_id,epoch,status,reason,created_by,activated_at)
values ('a4444444-4444-4444-8444-444444444444',1,'active','initial',
 'a1111111-1111-4111-8111-111111111111',pg_catalog.now());

insert into public.couple_crypto_epoch_members(couple_id,epoch,user_id,member_slot,member_joined_at)
values
 ('a4444444-4444-4444-8444-444444444444',1,'a1111111-1111-4111-8111-111111111111',1,'2026-12-01T00:00:00Z'),
 ('a4444444-4444-4444-8444-444444444444',1,'a2222222-2222-4222-8222-222222222222',2,'2026-12-02T00:00:00Z');

update public.couple_crypto_state set current_epoch=1,status='keys_ready'
where couple_id='a4444444-4444-4444-8444-444444444444';

insert into public.couple_quizzes(
 id,couple_id,created_by,recipient_id,title,questions,answers_shared_at,crypto_epoch,
 title_envelope,questions_envelope
) values (
 'a5555555-5555-4555-8555-555555555555',
 'a4444444-4444-4444-8444-444444444444',
 'a1111111-1111-4111-8111-111111111111',
 'a2222222-2222-4222-8222-222222222222',
 null,null,null,1,
 '{"version":1,"algorithm":"AES-GCM-256","epoch":1,"iv":"AAAAAAAAAAAAAAAA","ciphertext":"AAAAAAAAAAAAAAAAAAAAAA"}',
 '{"version":1,"algorithm":"AES-GCM-256","epoch":1,"iv":"BBBBBBBBBBBBBBBB","ciphertext":"BBBBBBBBBBBBBBBBBBBBBB"}'
);

select pg_catalog.set_config('request.jwt.claim.sub','a2222222-2222-4222-8222-222222222222',false);

insert into public.couple_quiz_answers(
 quiz_id,couple_id,responder_id,answers,shared_at,crypto_epoch,answers_envelope
) values (
 'a5555555-5555-4555-8555-555555555555',
 'a4444444-4444-4444-8444-444444444444',
 'a2222222-2222-4222-8222-222222222222',
 null,null,1,
 '{"version":1,"algorithm":"AES-GCM-256","epoch":1,"key_id":"a6666666-6666-4666-8666-666666666666","iv":"CCCCCCCCCCCCCCCC","ciphertext":"CCCCCCCCCCCCCCCCCCCCCC"}'
);

insert into public.couple_quiz_answer_key_envelopes(
 quiz_id,couple_id,responder_id,recipient_user_id,envelope_type,crypto_epoch,key_id,envelope
) values
 ('a5555555-5555-4555-8555-555555555555','a4444444-4444-4444-8444-444444444444',
  'a2222222-2222-4222-8222-222222222222','a2222222-2222-4222-8222-222222222222',
  'respondent',1,'a6666666-6666-4666-8666-666666666666',
  '{"version":1,"algorithm":"AES-GCM-256","epoch":1,"key_id":"a6666666-6666-4666-8666-666666666666","sender_id":"a2222222-2222-4222-8222-222222222222","recipient_id":"a2222222-2222-4222-8222-222222222222","payload":{"version":1,"algorithm":"AES-GCM-256","iv":"DDDDDDDDDDDDDDDD","ciphertext":"DDDDDDDDDDDDDDDDDDDDDD"}}');

-- Cliente autenticado nao pode inserir/alterar colunas E2E diretamente.
set role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','a1111111-1111-4111-8111-111111111111',false);
do $direct_quiz_write$
begin
  begin
    insert into public.couple_quizzes(
      id,couple_id,created_by,recipient_id,title,questions,crypto_epoch,title_envelope,questions_envelope
    ) values (
      'a7777777-7777-4777-8777-777777777777',
      'a4444444-4444-4444-8444-444444444444',
      'a1111111-1111-4111-8111-111111111111',
      'a2222222-2222-4222-8222-222222222222',
      'Tentativa direta','[{"id":"q1","text":"Teste"}]',1,
      '{"version":1,"algorithm":"AES-GCM-256","epoch":1,"iv":"AAAAAAAAAAAAAAAA","ciphertext":"AAAAAAAAAAAAAAAAAAAAAA"}',
      '{"version":1,"algorithm":"AES-GCM-256","epoch":1,"iv":"BBBBBBBBBBBBBBBB","ciphertext":"BBBBBBBBBBBBBBBBBBBBBB"}'
    );
    raise exception 'authenticated_inserted_encrypted_quiz_fields';
  exception when insufficient_privilege then
    null;
  end;
end
$direct_quiz_write$;
reset role;

set role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','a2222222-2222-4222-8222-222222222222',false);
do $direct_answer_write$
begin
  begin
    update public.couple_quiz_answers
       set answers_envelope='{"version":1,"algorithm":"AES-GCM-256","epoch":1,"key_id":"a6666666-6666-4666-8666-666666666666","iv":"EEEEEEEEEEEEEEEE","ciphertext":"EEEEEEEEEEEEEEEEEEEEEE"}'
     where quiz_id='a5555555-5555-4555-8555-555555555555';
    raise exception 'authenticated_updated_encrypted_answer_fields';
  exception when insufficient_privilege then
    null;
  end;
end
$direct_answer_write$;
reset role;

do $ciphertext_only$
begin
 if exists (
   select 1 from public.couple_quizzes
   where id='a5555555-5555-4555-8555-555555555555'
     and (title is not null or questions is not null)
 ) then raise exception 'encrypted_quiz_persisted_plaintext'; end if;
 if exists (
   select 1 from public.couple_quiz_answers
   where quiz_id='a5555555-5555-4555-8555-555555555555'
     and answers is not null
 ) then raise exception 'encrypted_answer_persisted_plaintext'; end if;
end
$ciphertext_only$;

-- O respondente pode ler apenas seu proprio envelope.
set role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','a2222222-2222-4222-8222-222222222222',false);
do $respondent$
begin
 if (select count(*) from public.couple_quiz_answer_key_envelopes) <> 1 then
  raise exception 'respondent_cannot_read_own_key_envelope';
 end if;
end
$respondent$;
reset role;

-- Criador nao pode ler a resposta nem seu envelope antes do compartilhamento.
set role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','a1111111-1111-4111-8111-111111111111',false);
do $creator_private$
begin
 if (select count(*) from public.couple_quiz_answer_key_envelopes) <> 0 then
  raise exception 'creator_reads_key_before_explicit_share';
 end if;
 if (select count(*) from public.couple_quiz_answers) <> 0 then
  raise exception 'creator_reads_answer_before_explicit_share';
 end if;
end
$creator_private$;
reset role;

-- Um terceiro nao pode ler nenhum envelope.
set role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','a3333333-3333-4333-8333-333333333333',false);
do $outsider$
begin
 if (select count(*) from public.couple_quiz_answer_key_envelopes) <> 0 then
  raise exception 'outsider_reads_answer_key_envelope';
 end if;
end
$outsider$;
reset role;

-- Compartilhamento explicito cria acesso apenas ao envelope enderecado ao criador.
update public.couple_quiz_answers set shared_at=pg_catalog.now()
 where quiz_id='a5555555-5555-4555-8555-555555555555';
update public.couple_quizzes set answers_shared_at=pg_catalog.now()
 where id='a5555555-5555-4555-8555-555555555555';

insert into public.couple_quiz_answer_key_envelopes(
 quiz_id,couple_id,responder_id,recipient_user_id,envelope_type,crypto_epoch,key_id,envelope
) values (
 'a5555555-5555-4555-8555-555555555555','a4444444-4444-4444-8444-444444444444',
 'a2222222-2222-4222-8222-222222222222','a1111111-1111-4111-8111-111111111111',
 'creator',1,'a6666666-6666-4666-8666-666666666666',
 '{"version":1,"algorithm":"AES-GCM-256","epoch":1,"key_id":"a6666666-6666-4666-8666-666666666666","sender_id":"a2222222-2222-4222-8222-222222222222","recipient_id":"a1111111-1111-4111-8111-111111111111","payload":{"version":1,"algorithm":"AES-GCM-256","iv":"EEEEEEEEEEEEEEEE","ciphertext":"EEEEEEEEEEEEEEEEEEEEEE"}}'
);

set role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','a1111111-1111-4111-8111-111111111111',false);
do $creator_shared$
begin
 if (select count(*) from public.couple_quiz_answer_key_envelopes) <> 1 then
  raise exception 'creator_cannot_read_only_envelope_shared_to_them';
 end if;
end
$creator_shared$;
reset role;

-- Revogacao dos marcadores esconde imediatamente o envelope do criador.
update public.couple_quiz_answers set shared_at=null
 where quiz_id='a5555555-5555-4555-8555-555555555555';
update public.couple_quizzes set answers_shared_at=null
 where id='a5555555-5555-4555-8555-555555555555';

set role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','a1111111-1111-4111-8111-111111111111',false);
do $creator_revoked$
begin
 if (select count(*) from public.couple_quiz_answer_key_envelopes) <> 0 then
  raise exception 'creator_reads_key_after_share_revoked';
 end if;
end
$creator_revoked$;
reset role;

-- O envelope do respondente permanece disponivel depois da revogacao.
set role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','a2222222-2222-4222-8222-222222222222',false);
do $respondent_after_revoke$
begin
 if (select count(*) from public.couple_quiz_answer_key_envelopes) <> 1 then
  raise exception 'respondent_lost_own_key_after_creator_revoke';
 end if;
end
$respondent_after_revoke$;
reset role;

-- O trigger rejeita chave do criador enderecada a terceiro.
do $wrong_recipient$
begin
  begin
    insert into public.couple_quiz_answer_key_envelopes(
      quiz_id,couple_id,responder_id,recipient_user_id,envelope_type,crypto_epoch,key_id,envelope
    ) values (
      'a5555555-5555-4555-8555-555555555555','a4444444-4444-4444-8444-444444444444',
      'a2222222-2222-4222-8222-222222222222','a3333333-3333-4333-8333-333333333333',
      'creator',1,'a6666666-6666-4666-8666-666666666666',
      '{"version":1,"algorithm":"AES-GCM-256","epoch":1,"key_id":"a6666666-6666-4666-8666-666666666666","sender_id":"a2222222-2222-4222-8222-222222222222","recipient_id":"a3333333-3333-4333-8333-333333333333","payload":{"version":1,"algorithm":"AES-GCM-256","iv":"FFFFFFFFFFFFFFFF","ciphertext":"FFFFFFFFFFFFFFFFFFFFFF"}}'
    );
    raise exception 'wrong_recipient_was_accepted';
  exception when check_violation then
    null;
  end;
end
$wrong_recipient$;

-- Somente o servidor pode inserir/remover envelopes; authenticated nao tem DML direto.
do $privileges$
begin
 if has_table_privilege('authenticated','public.couple_quiz_answer_key_envelopes','INSERT')
    or has_table_privilege('authenticated','public.couple_quiz_answer_key_envelopes','UPDATE')
    or has_table_privilege('authenticated','public.couple_quiz_answer_key_envelopes','DELETE') then
  raise exception 'authenticated_has_direct_write_on_key_envelopes';
 end if;
 if has_table_privilege('anon','public.couple_quiz_answer_key_envelopes','SELECT') then
  raise exception 'anon_can_select_key_envelopes';
 end if;
end
$privileges$;

-- Constraints rejeitam época divergente e campos extras no envelope.
do $invalid_envelopes$
begin
  begin
    update public.couple_quizzes
       set title_envelope='{"version":1,"algorithm":"AES-GCM-256","epoch":2,"iv":"AAAAAAAAAAAAAAAA","ciphertext":"AAAAAAAAAAAAAAAAAAAAAA"}'
     where id='a5555555-5555-4555-8555-555555555555';
    raise exception 'quiz_title_wrong_epoch_was_accepted';
  exception when check_violation then
    null;
  end;

  begin
    update public.couple_quizzes
       set questions_envelope='{"version":1,"algorithm":"AES-GCM-256","epoch":1,"iv":"AAAAAAAAAAAAAAAA","ciphertext":"AAAAAAAAAAAAAAAAAAAAAA","plaintext":"nao deve existir"}'
     where id='a5555555-5555-4555-8555-555555555555';
    raise exception 'quiz_questions_extra_field_was_accepted';
  exception when check_violation then
    null;
  end;

  begin
    update public.couple_quiz_answers
       set answers_envelope='{"version":1,"algorithm":"AES-GCM-256","epoch":2,"key_id":"a6666666-6666-4666-8666-666666666666","iv":"CCCCCCCCCCCCCCCC","ciphertext":"CCCCCCCCCCCCCCCCCCCCCC"}'
     where quiz_id='a5555555-5555-4555-8555-555555555555';
    raise exception 'answer_wrong_epoch_was_accepted';
  exception when check_violation then
    null;
  end;
end
$invalid_envelopes$;

-- Nao permite misturar plaintext e envelope na mesma linha.
do $mixed_storage_mode$
begin
  begin
    update public.couple_quizzes
       set title='plaintext indevido'
     where id='a5555555-5555-4555-8555-555555555555';
    raise exception 'quiz_mixed_plaintext_and_ciphertext_was_accepted';
  exception when check_violation then
    null;
  end;

  begin
    update public.couple_quiz_answers
       set answers='{"q1":"plaintext indevido"}'
     where quiz_id='a5555555-5555-4555-8555-555555555555';
    raise exception 'answer_mixed_plaintext_and_ciphertext_was_accepted';
  exception when check_violation then
    null;
  end;
end
$mixed_storage_mode$;

select 'Estrutura inicial e isolamento RLS dos envelopes de chave de quiz aprovados.' as resultado;

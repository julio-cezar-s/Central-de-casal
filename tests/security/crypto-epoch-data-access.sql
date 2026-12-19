-- Testes RLS por epoca para registros, quizzes e respostas.
-- PostgreSQL 17 descartavel; nao altera o banco de producao.
\set ON_ERROR_STOP on

insert into auth.users(id) values
 ('77777777-7777-4777-8777-777777777777'),
 ('88888888-8888-4888-8888-888888888888');

insert into public.couples(id,created_by) values
 ('99999999-9999-4999-8999-999999999999','77777777-7777-4777-8777-777777777777');

insert into public.couple_members(couple_id,user_id,slot,member_role,joined_at)
values
 ('99999999-9999-4999-8999-999999999999','77777777-7777-4777-8777-777777777777',1,'owner','2026-12-01T00:00:00Z'),
 ('99999999-9999-4999-8999-999999999999','88888888-8888-4888-8888-888888888888',2,'member','2026-12-02T00:00:00Z');

insert into public.couple_crypto_epochs(couple_id,epoch,status,reason,created_by,activated_at)
values('99999999-9999-4999-8999-999999999999',1,'active','initial',
 '77777777-7777-4777-8777-777777777777',pg_catalog.now());

insert into public.couple_crypto_epoch_members(
 couple_id,epoch,user_id,member_slot,member_joined_at
) values
 ('99999999-9999-4999-8999-999999999999',1,'77777777-7777-4777-8777-777777777777',1,'2026-12-01T00:00:00Z'),
 ('99999999-9999-4999-8999-999999999999',1,'88888888-8888-4888-8888-888888888888',2,'2026-12-02T00:00:00Z');

update public.couple_crypto_state
 set current_epoch=1,status='keys_ready'
 where couple_id='99999999-9999-4999-8999-999999999999';

insert into public.couple_records(id,couple_id,record_type,record_key,data,crypto_epoch)
values(
 'aaaaaaaa-9999-4999-8999-999999999999',
 '99999999-9999-4999-8999-999999999999',
 'note','legacy-note-1','{"txt":"conteudo legado"}',1
);

insert into public.couple_quizzes(
 id,couple_id,created_by,recipient_id,title,questions,answers_shared_at,crypto_epoch
) values(
 'bbbbbbbb-9999-4999-8999-999999999999',
 '99999999-9999-4999-8999-999999999999',
 '77777777-7777-4777-8777-777777777777',
 '88888888-8888-4888-8888-888888888888',
 'Quiz legado','[{"id":"q1","text":"Pergunta privada"}]',null,1
);

select pg_catalog.set_config('request.jwt.claim.sub','88888888-8888-4888-8888-888888888888',false);

insert into public.couple_quiz_answers(
 quiz_id,couple_id,responder_id,answers,shared_at,crypto_epoch
) values(
 'bbbbbbbb-9999-4999-8999-999999999999',
 '99999999-9999-4999-8999-999999999999',
 '88888888-8888-4888-8888-888888888888',
 '{"q1":"resposta privada"}',null,1
);

-- Ambos os participantes atuais do snapshot leem o registro e o quiz.
set role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','77777777-7777-4777-8777-777777777777',false);
do $owner_initial$ begin
 if (select count(*) from public.couple_records where id='aaaaaaaa-9999-4999-8999-999999999999')<>1 then
  raise exception 'snapshot_owner_cannot_read_record';
 end if;
 if (select count(*) from public.couple_quizzes where id='bbbbbbbb-9999-4999-8999-999999999999')<>1 then
  raise exception 'quiz_creator_cannot_read_quiz';
 end if;
 if (select count(*) from public.couple_quiz_answers where quiz_id='bbbbbbbb-9999-4999-8999-999999999999')<>0 then
  raise exception 'creator_reads_private_answer';
 end if;
end $owner_initial$;
reset role;

set role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','88888888-8888-4888-8888-888888888888',false);
do $respondent_initial$ begin
 if (select count(*) from public.couple_records where id='aaaaaaaa-9999-4999-8999-999999999999')<>1 then
  raise exception 'snapshot_recipient_cannot_read_record';
 end if;
 if (select count(*) from public.couple_quizzes where id='bbbbbbbb-9999-4999-8999-999999999999')<>1 then
  raise exception 'quiz_recipient_cannot_read_quiz';
 end if;
 if (select count(*) from public.couple_quiz_answers where quiz_id='bbbbbbbb-9999-4999-8999-999999999999')<>1 then
  raise exception 'respondent_cannot_read_private_answer';
 end if;
end $respondent_initial$;
reset role;

-- Compartilhamento explicito libera a resposta ao criador; revogar fecha novamente.
update public.couple_quiz_answers set shared_at=pg_catalog.now()
 where quiz_id='bbbbbbbb-9999-4999-8999-999999999999';
update public.couple_quizzes set answers_shared_at=pg_catalog.now()
 where id='bbbbbbbb-9999-4999-8999-999999999999';

set role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','77777777-7777-4777-8777-777777777777',false);
do $shared_answer$ begin
 if (select count(*) from public.couple_quiz_answers where quiz_id='bbbbbbbb-9999-4999-8999-999999999999')<>1 then
  raise exception 'creator_cannot_read_explicitly_shared_answer';
 end if;
end $shared_answer$;
reset role;

update public.couple_quiz_answers set shared_at=null
 where quiz_id='bbbbbbbb-9999-4999-8999-999999999999';
update public.couple_quizzes set answers_shared_at=null
 where id='bbbbbbbb-9999-4999-8999-999999999999';

set role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','77777777-7777-4777-8777-777777777777',false);
do $revoked_share$ begin
 if (select count(*) from public.couple_quiz_answers where quiz_id='bbbbbbbb-9999-4999-8999-999999999999')<>0 then
  raise exception 'creator_reads_answer_after_share_revoked';
 end if;
end $revoked_share$;
reset role;

-- A segunda pessoa sai. A época antiga permanece legível ao membro restante,
-- mas a identidade revogada perde o acesso, inclusive à própria resposta.
update public.couple_members set revoked_at=pg_catalog.now()
 where couple_id='99999999-9999-4999-8999-999999999999'
   and user_id='88888888-8888-4888-8888-888888888888';
select private.cc_mark_crypto_rotation('99999999-9999-4999-8999-999999999999','member_left');

set role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','88888888-8888-4888-8888-888888888888',false);
do $revoked_member$ begin
 if (select count(*) from public.couple_records)<>0 then
  raise exception 'revoked_member_reads_old_records';
 end if;
 if (select count(*) from public.couple_quizzes)<>0 then
  raise exception 'revoked_member_reads_old_quizzes';
 end if;
 if (select count(*) from public.couple_quiz_answers)<>0 then
  raise exception 'revoked_member_reads_old_answers';
 end if;
end $revoked_member$;
reset role;

set role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','77777777-7777-4777-8777-777777777777',false);
do $remaining_member$ begin
 if (select count(*) from public.couple_records where crypto_epoch=1)<>1 then
  raise exception 'remaining_member_cannot_read_old_epoch_for_reencryption';
 end if;
 if (select count(*) from public.couple_quizzes where crypto_epoch=1)<>1 then
  raise exception 'remaining_member_cannot_read_old_quiz_for_migration';
 end if;
end $remaining_member$;
reset role;

-- A epoca nova solo permite que o membro remanescente leia dados migrados.
set role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','77777777-7777-4777-8777-777777777777',false);
select public.begin_couple_crypto_epoch('99999999-9999-4999-8999-999999999999','member_left');

insert into public.couple_crypto_epoch_public_keys(
 couple_id,epoch,user_id,public_key,fingerprint
) values(
 '99999999-9999-4999-8999-999999999999',2,
 '77777777-7777-4777-8777-777777777777',
 '{"kty":"EC","crv":"P-256","x":"EEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEE","y":"FFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFF"}',
 repeat('E',64)
);

insert into public.couple_crypto_epoch_key_envelopes(
 couple_id,epoch,recipient_user_id,created_by,envelope
) values(
 '99999999-9999-4999-8999-999999999999',2,
 '77777777-7777-4777-8777-777777777777',
 '77777777-7777-4777-8777-777777777777',
 '{"version":"1","algorithm":"AES-GCM-256","kdf":"ECDH-HKDF-SHA256","iv":"EEEEEEEEEEEEEEEE","ciphertext":"EEEEEEEEEEEEEEEEEEEEEE"}'
);

select public.activate_couple_crypto_epoch('99999999-9999-4999-8999-999999999999',2);
reset role;

insert into public.couple_records(id,couple_id,record_type,record_key,data,crypto_epoch)
values(
 'cccccccc-9999-4999-8999-999999999999',
 '99999999-9999-4999-8999-999999999999',
 'note','encrypted-note-2',
 '{"version":"1","algorithm":"AES-GCM-256","epoch":2,"iv":"EEEEEEEEEEEEEEEE","ciphertext":"EEEEEEEEEEEEEEEEEEEEEE"}',2
);

set role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','77777777-7777-4777-8777-777777777777',false);
do $new_epoch_owner$ begin
 if (select count(*) from public.couple_records where crypto_epoch=2)<>1 then
  raise exception 'owner_cannot_read_active_new_epoch';
 end if;
end $new_epoch_owner$;
reset role;

-- Reentrada cria nova geracao joined_at: nao reabre epocas 1 nem 2.
update public.couple_members
 set revoked_at=null,joined_at='2026-12-18T00:00:00Z',slot=2,member_role='member'
 where couple_id='99999999-9999-4999-8999-999999999999'
   and user_id='88888888-8888-4888-8888-888888888888';
select private.cc_mark_crypto_rotation('99999999-9999-4999-8999-999999999999','member_joined');

set role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','88888888-8888-4888-8888-888888888888',false);
do $rejoined_member$ begin
 if (select count(*) from public.couple_records)<>0 then
  raise exception 'rejoined_member_reads_old_records';
 end if;
 if (select count(*) from public.couple_quizzes)<>0 then
  raise exception 'rejoined_member_reads_old_quizzes';
 end if;
 if (select count(*) from public.couple_quiz_answers)<>0 then
  raise exception 'rejoined_member_reads_old_answers';
 end if;
end $rejoined_member$;
reset role;

-- Epoca pendente nunca libera linhas, nem mesmo para seus novos participantes.
set role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','77777777-7777-4777-8777-777777777777',false);
select public.begin_couple_crypto_epoch('99999999-9999-4999-8999-999999999999','member_joined');
reset role;

insert into public.couple_records(id,couple_id,record_type,record_key,data,crypto_epoch)
values(
 'dddddddd-9999-4999-8999-999999999999',
 '99999999-9999-4999-8999-999999999999',
 'note','pending-record',
 '{"version":"1","algorithm":"AES-GCM-256","epoch":3,"iv":"GGGGGGGGGGGGGGGG","ciphertext":"GGGGGGGGGGGGGGGGGGGGGG"}',3
);

set role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','77777777-7777-4777-8777-777777777777',false);
do $pending_owner$ begin
 if (select count(*) from public.couple_records where crypto_epoch=3)<>0 then
  raise exception 'pending_epoch_visible_to_owner';
 end if;
end $pending_owner$;
reset role;

set role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','88888888-8888-4888-8888-888888888888',false);
do $pending_rejoiner$ begin
 if (select count(*) from public.couple_records where crypto_epoch=3)<>0 then
  raise exception 'pending_epoch_visible_to_rejoiner';
 end if;
end $pending_rejoiner$;
reset role;

select 'RLS por época aprovado: registros, quizzes, respostas privadas, revogacao, reentrada e bloqueio de epoca pendente.' as resultado;

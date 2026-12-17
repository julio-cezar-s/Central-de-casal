-- Testes reais de DDL/RLS em PostgreSQL descartavel.
\set ON_ERROR_STOP on

insert into auth.users(id) values
 ('11111111-1111-4111-8111-111111111111'),
 ('22222222-2222-4222-8222-222222222222'),
 ('33333333-3333-4333-8333-333333333333');

insert into public.couples(id,created_by) values
 ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','11111111-1111-4111-8111-111111111111');

insert into public.couple_members(couple_id,user_id,slot,joined_at) values
 ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','11111111-1111-4111-8111-111111111111',1,'2026-12-01T00:00:00Z'),
 ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','22222222-2222-4222-8222-222222222222',2,'2026-12-02T00:00:00Z');

-- Criar snapshot da epoca inicial como faria a RPC.
set role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','11111111-1111-4111-8111-111111111111',false);
select public.begin_couple_crypto_epoch('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','initial');

insert into public.couple_crypto_epoch_public_keys
 (couple_id,epoch,user_id,public_key,fingerprint)
values
 ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',1,'11111111-1111-4111-8111-111111111111',
  '{"kty":"EC","crv":"P-256","x":"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA","y":"BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB"}',repeat('A',64));

do $own_key$ begin
  begin
    insert into public.couple_crypto_epoch_public_keys
     (couple_id,epoch,user_id,public_key,fingerprint)
    values
     ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',1,'22222222-2222-4222-8222-222222222222',
      '{"kty":"EC","crv":"P-256","x":"CCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCC","y":"DDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDD"}',repeat('B',64));
    raise exception 'another_member_public_key_insert_was_allowed';
  exception when others then
    if sqlerrm='another_member_public_key_insert_was_allowed' then raise; end if;
    if sqlstate not in ('42501','23503') then raise; end if;
  end;
end $own_key$;
reset role;

set role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','22222222-2222-4222-8222-222222222222',false);
insert into public.couple_crypto_epoch_public_keys
 (couple_id,epoch,user_id,public_key,fingerprint)
values
 ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',1,'22222222-2222-4222-8222-222222222222',
  '{"kty":"EC","crv":"P-256","x":"CCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCC","y":"DDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDD"}',repeat('B',64));
reset role;

-- Cada pessoa confirma a fingerprint do parceiro, e só depois envia o envelope para ele.
set role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','11111111-1111-4111-8111-111111111111',false);
insert into public.couple_crypto_epoch_fingerprint_confirmations
 (couple_id,epoch,confirmer_user_id,subject_user_id,fingerprint)
values ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',1,
 '11111111-1111-4111-8111-111111111111','22222222-2222-4222-8222-222222222222',repeat('B',64));
insert into public.couple_crypto_epoch_key_envelopes
 (couple_id,epoch,recipient_user_id,created_by,envelope)
values ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',1,
 '22222222-2222-4222-8222-222222222222','11111111-1111-4111-8111-111111111111',
 '{"version":"1","algorithm":"AES-GCM-256","kdf":"ECDH-HKDF-SHA256","iv":"AAAAAAAAAAAAAAAA","ciphertext":"AAAAAAAAAAAAAAAAAAAAAA"}');

-- O remetente nao pode ler o envelope destinado ao parceiro.
do $recipient_only$ begin
  if (select count(*) from public.couple_crypto_epoch_key_envelopes) <> 0 then
    raise exception 'sender_read_recipient_envelope';
  end if;
end $recipient_only$;
reset role;

set role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','22222222-2222-4222-8222-222222222222',false);
insert into public.couple_crypto_epoch_fingerprint_confirmations
 (couple_id,epoch,confirmer_user_id,subject_user_id,fingerprint)
values ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',1,
 '22222222-2222-4222-8222-222222222222','11111111-1111-4111-8111-111111111111',repeat('A',64));
insert into public.couple_crypto_epoch_key_envelopes
 (couple_id,epoch,recipient_user_id,created_by,envelope)
values ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',1,
 '11111111-1111-4111-8111-111111111111','22222222-2222-4222-8222-222222222222',
 '{"version":"1","algorithm":"AES-GCM-256","kdf":"ECDH-HKDF-SHA256","iv":"BBBBBBBBBBBBBBBB","ciphertext":"BBBBBBBBBBBBBBBBBBBBBB"}');

do $recipient_only$ begin
  if (select count(*) from public.couple_crypto_epoch_key_envelopes) <> 1 then
    raise exception 'recipient_cannot_read_own_envelope';
  end if;
end $recipient_only$;
select public.activate_couple_crypto_epoch('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',1);
reset role;

-- Epoch ativa significa chaves prontas, nao sincronizacao liberada.
do $sync_guard$ begin
  if (select status from public.couple_crypto_state
      where couple_id='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa') <> 'keys_ready' then
    raise exception 'epoch_did_not_reach_keys_ready';
  end if;
  if (select sync_enabled from public.couple_crypto_state
      where couple_id='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa') is distinct from false then
    raise exception 'sync_enabled_before_data_migration';
  end if;
end $sync_guard$;

-- Um terceiro autenticado nao ve a epoca nem as chaves.
set role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','33333333-3333-4333-8333-333333333333',false);
do $outsider$ begin
  if (select count(*) from public.couple_crypto_epochs) <> 0 then
    raise exception 'outsider_reads_epoch';
  end if;
  if (select count(*) from public.couple_crypto_epoch_public_keys) <> 0 then
    raise exception 'outsider_reads_public_keys';
  end if;
end $outsider$;
reset role;

-- Revogacao e marca de rotacao devem ocorrer na mesma transacao no fluxo real.
begin;
update public.couple_members set revoked_at=pg_catalog.now()
 where couple_id='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'
   and user_id='22222222-2222-4222-8222-222222222222';
select private.cc_mark_crypto_rotation('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','member_left');
commit;

set role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','22222222-2222-4222-8222-222222222222',false);
do $revoked$ begin
  if (select count(*) from public.couple_crypto_epoch_public_keys) <> 0 then
    raise exception 'revoked_member_reads_old_epoch_keys';
  end if;
end $revoked$;
reset role;

-- Reentrada reativa a linha historica com novo joined_at; a epoca antiga nao volta a ser visivel.
update public.couple_members
 set revoked_at=null, joined_at='2026-12-17T00:00:00Z'
 where couple_id='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'
   and user_id='22222222-2222-4222-8222-222222222222';

set role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','22222222-2222-4222-8222-222222222222',false);
do $rejoin$ begin
  if (select count(*) from public.couple_crypto_epoch_public_keys) <> 0 then
    raise exception 'rejoined_member_reads_previous_membership_epoch';
  end if;
end $rejoin$;
reset role;

-- A nova epoca nao aceita reutilizar a fingerprint antiga da mesma identidade.
reset role;
select private.cc_mark_crypto_rotation('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','manual');
set role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','11111111-1111-4111-8111-111111111111',false);
select public.begin_couple_crypto_epoch('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','manual');
do $fingerprint_reuse$ begin
  begin
    insert into public.couple_crypto_epoch_public_keys
     (couple_id,epoch,user_id,public_key,fingerprint)
    values
     ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',2,'11111111-1111-4111-8111-111111111111',
      '{"kty":"EC","crv":"P-256","x":"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA","y":"BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB"}',repeat('A',64));
    raise exception 'old_fingerprint_reuse_allowed';
  exception when others then
    if sqlerrm='old_fingerprint_reuse_allowed' then raise; end if;
    if sqlstate <> '23505' then raise; end if;
  end;
end $fingerprint_reuse$;
do $incomplete_epoch$ begin
  begin
    perform public.activate_couple_crypto_epoch('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',2);
    raise exception 'incomplete_epoch_activation_was_allowed';
  exception when others then
    if sqlerrm='incomplete_epoch_activation_was_allowed' then raise; end if;
    if sqlerrm<>'missing_public_key_or_dek_envelope' then raise; end if;
  end;
end $incomplete_epoch$;
reset role;

-- Solo: um membro pode criar envelope para si mesmo sem confirmacao de terceiro.
insert into auth.users(id) values ('44444444-4444-4444-8444-444444444444');
insert into public.couples(id,created_by) values
 ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb','44444444-4444-4444-8444-444444444444');
insert into public.couple_members(couple_id,user_id,slot,joined_at) values
 ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb','44444444-4444-4444-8444-444444444444',1,'2026-12-01T00:00:00Z');

set role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','44444444-4444-4444-8444-444444444444',false);
select public.begin_couple_crypto_epoch('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb','initial');
insert into public.couple_crypto_epoch_public_keys
 (couple_id,epoch,user_id,public_key,fingerprint)
values
 ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',1,'44444444-4444-4444-8444-444444444444',
  '{"kty":"EC","crv":"P-256","x":"EEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEE","y":"FFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFF"}',repeat('F',64));
insert into public.couple_crypto_epoch_key_envelopes
 (couple_id,epoch,recipient_user_id,created_by,envelope)
values
 ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',1,'44444444-4444-4444-8444-444444444444',
  '44444444-4444-4444-8444-444444444444',
  '{"version":"1","algorithm":"AES-GCM-256","kdf":"ECDH-HKDF-SHA256","iv":"CCCCCCCCCCCCCCCC","ciphertext":"CCCCCCCCCCCCCCCCCCCCCC"}');
select public.activate_couple_crypto_epoch('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',1);
reset role;

-- Anon nao possui grants de leitura/escrita nas tabelas de chave.
do $privileges$ begin
  if pg_catalog.has_table_privilege('anon','public.couple_crypto_epoch_public_keys','select') then
    raise exception 'anon_has_public_key_select';
  end if;
  if pg_catalog.has_table_privilege('anon','public.couple_crypto_epoch_key_envelopes','insert') then
    raise exception 'anon_has_envelope_insert';
  end if;
  if pg_catalog.has_table_privilege('authenticated','public.couple_crypto_epoch_public_keys','update') then
    raise exception 'authenticated_can_update_public_keys';
  end if;
  if pg_catalog.has_table_privilege('authenticated','public.couple_crypto_epoch_key_envelopes','delete') then
    raise exception 'authenticated_can_delete_envelopes';
  end if;
end $privileges$;

select 'Schema de épocas aprovado: RLS, envelopes por destinatário, confirmação mútua, rotação, reentrada e bloqueio de sync.' as resultado;

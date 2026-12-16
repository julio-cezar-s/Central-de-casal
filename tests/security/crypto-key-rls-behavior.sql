-- Testes comportamentais RLS: dois membros e um usuario sem vinculo.
-- Requer que crypto-key-storage-draft.sql e o teste de catalogo ja tenham passado.

\set ON_ERROR_STOP on

-- Participante A cria o proprio cofre e publica sua chave.
begin;
set local role authenticated;
select set_config('request.jwt.claim.sub','11111111-1111-4111-8111-111111111111',true);

insert into public.user_crypto_private_keys(user_id,vault,encrypted_private_key)
values (
  '11111111-1111-4111-8111-111111111111',
  '{"version":1,"passwordEnvelope":{"version":1,"algorithm":"AES-GCM-256","kdf":"PBKDF2-SHA256","iterations":600000,"salt":"AAAAAAAAAAAAAAAAAAAAAA","iv":"AAAAAAAAAAAAAAAA","ciphertext":"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA"},"recoveryEnvelope":{"version":1,"algorithm":"AES-GCM-256","kdf":"PBKDF2-SHA256","iterations":600000,"salt":"BBBBBBBBBBBBBBBBBBBBBB","iv":"BBBBBBBBBBBBBBBB","ciphertext":"BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB"}}',
  '{"version":1,"algorithm":"AES-GCM-256","iv":"AAAAAAAAAAAAAAAA","ciphertext":"AAAAAAAAAAAAAAAAAAAAAA"}'
);

insert into public.couple_member_public_keys(couple_id,user_id,public_key,fingerprint)
values (
  'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
  '11111111-1111-4111-8111-111111111111',
  '{"kty":"EC","crv":"P-256","x":"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA","y":"BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB"}',
  repeat('A',64)
);
commit;

-- Participante B cria o proprio cofre e publica sua chave.
begin;
set local role authenticated;
select set_config('request.jwt.claim.sub','22222222-2222-4222-8222-222222222222',true);

insert into public.user_crypto_private_keys(user_id,vault,encrypted_private_key)
values (
  '22222222-2222-4222-8222-222222222222',
  '{"version":1,"passwordEnvelope":{"version":1,"algorithm":"AES-GCM-256","kdf":"PBKDF2-SHA256","iterations":600000,"salt":"CCCCCCCCCCCCCCCCCCCCCC","iv":"CCCCCCCCCCCCCCCC","ciphertext":"CCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCC"},"recoveryEnvelope":{"version":1,"algorithm":"AES-GCM-256","kdf":"PBKDF2-SHA256","iterations":600000,"salt":"DDDDDDDDDDDDDDDDDDDDDD","iv":"DDDDDDDDDDDDDDDD","ciphertext":"DDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDD"}}',
  '{"version":1,"algorithm":"AES-GCM-256","iv":"BBBBBBBBBBBBBBBB","ciphertext":"BBBBBBBBBBBBBBBBBBBBBB"}'
);

insert into public.couple_member_public_keys(couple_id,user_id,public_key,fingerprint)
values (
  'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
  '22222222-2222-4222-8222-222222222222',
  '{"kty":"EC","crv":"P-256","x":"CCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCC","y":"DDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDD"}',
  repeat('B',64)
);
commit;

-- A nao consegue ler o cofre de B, mas le as duas chaves publicas do casal.
begin;
set local role authenticated;
select set_config('request.jwt.claim.sub','11111111-1111-4111-8111-111111111111',true);
do $$
declare n integer;
begin
  select count(*) into n from public.user_crypto_private_keys;
  if n <> 1 then raise exception 'Falha: A visualizou cofre alheio ou nao visualizou o proprio'; end if;
  select count(*) into n from public.couple_member_public_keys;
  if n <> 2 then raise exception 'Falha: A nao visualiza exatamente as duas chaves publicas'; end if;
  update public.user_crypto_private_keys set vault = vault
   where user_id = '11111111-1111-4111-8111-111111111111';
  if not found then raise exception 'Falha: A nao pode atualizar o proprio vault'; end if;
end
$$;
commit;

-- B tambem nao consegue ler o cofre de A e enxerga as duas chaves publicas.
begin;
set local role authenticated;
select set_config('request.jwt.claim.sub','22222222-2222-4222-8222-222222222222',true);
do $$
declare n integer;
begin
  select count(*) into n from public.user_crypto_private_keys;
  if n <> 1 then raise exception 'Falha: B visualizou cofre alheio ou nao visualizou o proprio'; end if;
  select count(*) into n from public.couple_member_public_keys;
  if n <> 2 then raise exception 'Falha: B nao visualiza exatamente as duas chaves publicas'; end if;
end
$$;
commit;

-- Terceiro usuario nao ve as chaves e nao pode publicar uma chave no casal.
begin;
set local role authenticated;
select set_config('request.jwt.claim.sub','33333333-3333-4333-8333-333333333333',true);
do $$
declare n integer;
begin
  select count(*) into n from public.couple_member_public_keys;
  if n <> 0 then raise exception 'Falha: usuario sem vinculo visualizou chaves do casal'; end if;
  begin
    insert into public.couple_member_public_keys(couple_id,user_id,public_key,fingerprint)
    values (
      'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
      '33333333-3333-4333-8333-333333333333',
      '{"kty":"EC","crv":"P-256","x":"EEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEE","y":"FFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFF"}',
      repeat('C',64)
    );
    raise exception 'Falha: usuario sem vinculo conseguiu inserir chave publica';
  exception when insufficient_privilege then null;
  end;
end
$$;
commit;

-- A nao pode trocar chave privada cifrada nem excluir o cofre.
begin;
set local role authenticated;
select set_config('request.jwt.claim.sub','11111111-1111-4111-8111-111111111111',true);
do $$
begin
  begin
    update public.user_crypto_private_keys
       set encrypted_private_key = encrypted_private_key
     where user_id = '11111111-1111-4111-8111-111111111111';
    raise exception 'Falha: UPDATE de encrypted_private_key foi permitido';
  exception when insufficient_privilege then null;
  end;

  begin
    delete from public.user_crypto_private_keys
     where user_id = '11111111-1111-4111-8111-111111111111';
    raise exception 'Falha: DELETE do cofre foi permitido';
  exception when insufficient_privilege then null;
  end;
end
$$;
commit;

select 'RLS comportamental aprovado: isolamento dos cofres, leitura de chaves do casal, bloqueio de nao membro e restricoes de escrita.' as resultado;


-- Rejeita tentativa de A inserir um cofre em nome de B.
begin;
set local role authenticated;
select set_config('request.jwt.claim.sub','11111111-1111-4111-8111-111111111111',true);
do $$
begin
  begin
    insert into public.user_crypto_private_keys(user_id,vault,encrypted_private_key)
    values (
      '22222222-2222-4222-8222-222222222222',
      '{"version":1,"passwordEnvelope":{"version":1,"algorithm":"AES-GCM-256","kdf":"PBKDF2-SHA256","iterations":600000,"salt":"AAAAAAAAAAAAAAAAAAAAAA","iv":"AAAAAAAAAAAAAAAA","ciphertext":"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA"},"recoveryEnvelope":{"version":1,"algorithm":"AES-GCM-256","kdf":"PBKDF2-SHA256","iterations":600000,"salt":"BBBBBBBBBBBBBBBBBBBBBB","iv":"BBBBBBBBBBBBBBBB","ciphertext":"BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB"}}',
      '{"version":1,"algorithm":"AES-GCM-256","iv":"AAAAAAAAAAAAAAAA","ciphertext":"AAAAAAAAAAAAAAAAAAAAAA"}'
    );
    raise exception 'Falha: A conseguiu inserir cofre em nome de B';
  exception when insufficient_privilege then null;
  end;

  begin
    insert into public.couple_member_public_keys(couple_id,user_id,public_key,fingerprint)
    values (
      'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
      '22222222-2222-4222-8222-222222222222',
      '{"kty":"EC","crv":"P-256","x":"CCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCC","y":"DDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDD"}',
      repeat('B',64)
    );
    raise exception 'Falha: A conseguiu publicar chave em nome de B';
  exception when insufficient_privilege then null;
  end;

  -- A nao pode alterar a linha privada de B; RLS deve ocultar a linha.
  update public.user_crypto_private_keys
     set vault = vault
   where user_id = '22222222-2222-4222-8222-222222222222';
  if found then raise exception 'Falha: A alterou o cofre de B'; end if;
end
$$;
commit;

-- Usuario externo nao visualiza nenhum cofre privado.
begin;
set local role authenticated;
select set_config('request.jwt.claim.sub','33333333-3333-4333-8333-333333333333',true);
do $$
declare n integer;
begin
  select count(*) into n from public.user_crypto_private_keys;
  if n <> 0 then raise exception 'Falha: usuario externo visualizou cofres privados'; end if;
end
$$;
commit;

-- A nao pode alterar a chave publica publicada nem remove-la.
begin;
set local role authenticated;
select set_config('request.jwt.claim.sub','11111111-1111-4111-8111-111111111111',true);
do $$
begin
  begin
    update public.couple_member_public_keys
       set fingerprint = repeat('F',64)
     where user_id = '11111111-1111-4111-8111-111111111111';
    raise exception 'Falha: UPDATE de chave publica foi permitido';
  exception when insufficient_privilege then null;
  end;

  begin
    delete from public.couple_member_public_keys
     where user_id = '11111111-1111-4111-8111-111111111111';
    raise exception 'Falha: DELETE de chave publica foi permitido';
  exception when insufficient_privilege then null;
  end;
end
$$;
commit;

select 'Testes negativos adicionais aprovados: insercao em nome de terceiros, acesso externo a cofres, alteracao de cofre alheio e imutabilidade de chaves publicas.' as resultado;

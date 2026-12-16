-- RASCUNHO DE MIGRACAO — NAO APLICAR NA PRODUCAO AINDA.
-- Central de Casal: armazenamento de cofre por usuario e chaves publicas por casal.
-- Compatibilidade conferida com couple_members(couple_id,user_id) e
-- private.is_active_couple_member(uuid), existentes no projeto em 2026-12-16.
--
-- O cofre guarda somente envelopes AES-GCM; o Supabase nunca recebe senha,
-- codigo de recuperacao, chave de dados ou chave privada em texto aberto.
-- Esta primeira versao e append-only para chaves ECDH: sem UPDATE/DELETE.
-- A atualizacao de vault permite apenas trocar envelopes de senha/recuperacao.

create table public.user_crypto_private_keys (
  user_id uuid primary key references auth.users(id) on delete cascade,
  vault jsonb not null,
  encrypted_private_key jsonb not null,
  key_version smallint not null default 1 check (key_version = 1),
  created_at timestamptz not null default now(),

  constraint user_crypto_private_keys_vault_shape check (
    case when jsonb_typeof(vault) = 'object' then
      (vault - array['version','passwordEnvelope','recoveryEnvelope']) = '{}'::jsonb
      and vault ?& array['version','passwordEnvelope','recoveryEnvelope']
      and vault ->> 'version' = '1'
      and case when jsonb_typeof(vault -> 'passwordEnvelope') = 'object' then
        ((vault -> 'passwordEnvelope') - array['version','algorithm','kdf','iterations','salt','iv','ciphertext']) = '{}'::jsonb
        and (vault -> 'passwordEnvelope') ?& array['version','algorithm','kdf','iterations','salt','iv','ciphertext']
        and vault -> 'passwordEnvelope' ->> 'version' = '1'
        and vault -> 'passwordEnvelope' ->> 'algorithm' = 'AES-GCM-256'
        and vault -> 'passwordEnvelope' ->> 'kdf' = 'PBKDF2-SHA256'
        and vault -> 'passwordEnvelope' ->> 'iterations' = '600000'
        and vault -> 'passwordEnvelope' ->> 'salt' ~ '^[A-Za-z0-9_-]{22}$'
        and vault -> 'passwordEnvelope' ->> 'iv' ~ '^[A-Za-z0-9_-]{16}$'
        and vault -> 'passwordEnvelope' ->> 'ciphertext' ~ '^[A-Za-z0-9_-]{64}$'
      else false end
      and case when jsonb_typeof(vault -> 'recoveryEnvelope') = 'object' then
        ((vault -> 'recoveryEnvelope') - array['version','algorithm','kdf','iterations','salt','iv','ciphertext']) = '{}'::jsonb
        and (vault -> 'recoveryEnvelope') ?& array['version','algorithm','kdf','iterations','salt','iv','ciphertext']
        and vault -> 'recoveryEnvelope' ->> 'version' = '1'
        and vault -> 'recoveryEnvelope' ->> 'algorithm' = 'AES-GCM-256'
        and vault -> 'recoveryEnvelope' ->> 'kdf' = 'PBKDF2-SHA256'
        and vault -> 'recoveryEnvelope' ->> 'iterations' = '600000'
        and vault -> 'recoveryEnvelope' ->> 'salt' ~ '^[A-Za-z0-9_-]{22}$'
        and vault -> 'recoveryEnvelope' ->> 'iv' ~ '^[A-Za-z0-9_-]{16}$'
        and vault -> 'recoveryEnvelope' ->> 'ciphertext' ~ '^[A-Za-z0-9_-]{64}$'
      else false end
    else false end
  ),

  constraint user_crypto_private_keys_envelope_shape check (
    case when jsonb_typeof(encrypted_private_key) = 'object' then
      (encrypted_private_key - array['version','algorithm','iv','ciphertext']) = '{}'::jsonb
      and encrypted_private_key ?& array['version','algorithm','iv','ciphertext']
      and encrypted_private_key ->> 'version' = '1'
      and encrypted_private_key ->> 'algorithm' = 'AES-GCM-256'
      and encrypted_private_key ->> 'iv' ~ '^[A-Za-z0-9_-]{16}$'
      and encrypted_private_key ->> 'ciphertext' ~ '^[A-Za-z0-9_-]{22,}$'
    else false end
  )
);

alter table public.user_crypto_private_keys enable row level security;
revoke all on table public.user_crypto_private_keys from public, anon, authenticated, service_role;
grant select, insert on table public.user_crypto_private_keys to authenticated;
grant update (vault) on table public.user_crypto_private_keys to authenticated;

create policy user_crypto_private_keys_select_own
  on public.user_crypto_private_keys for select to authenticated
  using ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_insert_own
  on public.user_crypto_private_keys for insert to authenticated
  with check ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_update_own_vault
  on public.user_crypto_private_keys for update to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);


create table public.couple_member_public_keys (
  couple_id uuid not null,
  user_id uuid not null,
  key_version smallint not null default 1 check (key_version = 1),
  curve text not null default 'P-256' check (curve = 'P-256'),
  public_key jsonb not null,
  fingerprint char(64) not null check (fingerprint ~ '^[A-F0-9]{64}$'),
  created_at timestamptz not null default now(),

  primary key (couple_id, user_id),
  constraint couple_member_public_keys_member_fk
    foreign key (couple_id, user_id)
    references public.couple_members(couple_id, user_id)
    on delete restrict,

  constraint couple_member_public_keys_jwk_shape check (
    case when jsonb_typeof(public_key) = 'object' then
      (public_key - array['kty','crv','x','y']) = '{}'::jsonb
      and public_key ?& array['kty','crv','x','y']
      and public_key ->> 'kty' = 'EC'
      and public_key ->> 'crv' = 'P-256'
      and public_key ->> 'x' ~ '^[A-Za-z0-9_-]{43}$'
      and public_key ->> 'y' ~ '^[A-Za-z0-9_-]{43}$'
    else false end
  )
);

alter table public.couple_member_public_keys enable row level security;
revoke all on table public.couple_member_public_keys from public, anon, authenticated, service_role;
grant select, insert on table public.couple_member_public_keys to authenticated;

create policy couple_member_public_keys_select_active_members
  on public.couple_member_public_keys for select to authenticated
  using ((select private.is_active_couple_member(couple_id)));

create policy couple_member_public_keys_insert_own_active_membership
  on public.couple_member_public_keys for insert to authenticated
  with check (
    (select auth.uid()) = user_id
    and (select private.is_active_couple_member(couple_id))
  );

-- TESTES OBRIGATORIOS ANTES DE APLICAR:
-- 1. A nao consegue ler nem alterar o cofre privado de B.
-- 2. A e B leem ambas as chaves publicas do proprio casal.
-- 3. Usuario sem vinculo nao le nem insere chaves publicas desse casal.
-- 4. INSERT com user_id de outra pessoa e rejeitado.
-- 5. UPDATE de encrypted_private_key, key_version ou DELETE sao negados.
-- 6. UPDATE de vault so e permitido na linha do proprio usuario.
-- 7. Confirmar que service_role e anon nao possuem grants nas duas tabelas.
-- 8. Executar os Security Advisors do Supabase depois da migracao.

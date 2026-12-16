-- RASCUNHO — NÃO APLICAR DIRETAMENTE.
-- Preparação para armazenamento de chaves E2E da Central de Casal.
-- Revisado contra o esquema existente em 2026-12-16.
--
-- Objetivos:
-- 1) O Supabase guarda apenas envelopes criptografados da conta.
-- 2) Cada usuário só lê e insere seu próprio cofre/chave privada.
-- 3) A chave pública é visível somente aos membros ativos do casal.
-- 4) Não há UPDATE/DELETE da chave ECDH privada ou pública nesta primeira versão.
-- 5) A troca/rotação de chaves será um fluxo separado e autenticado.

begin;

create table public.user_crypto_private_keys (
  user_id uuid primary key references auth.users(id) on delete cascade,
  vault jsonb not null,
  encrypted_private_key jsonb not null,
  key_version smallint not null default 1 check (key_version = 1),
  created_at timestamptz not null default now(),

  constraint user_crypto_private_keys_vault_shape check (
    case
      when jsonb_typeof(vault) <> 'object' then false
      else
        jsonb_object_length(vault) = 3
        and vault ?& array['version', 'passwordEnvelope', 'recoveryEnvelope']
        and vault ->> 'version' = '1'
        and case
          when jsonb_typeof(vault -> 'passwordEnvelope') <> 'object' then false
          else
            jsonb_object_length(vault -> 'passwordEnvelope') = 7
            and (vault -> 'passwordEnvelope') ?& array['version', 'algorithm', 'kdf', 'iterations', 'salt', 'iv', 'ciphertext']
            and vault -> 'passwordEnvelope' ->> 'version' = '1'
            and vault -> 'passwordEnvelope' ->> 'algorithm' = 'AES-GCM-256'
            and vault -> 'passwordEnvelope' ->> 'kdf' = 'PBKDF2-SHA256'
            and vault -> 'passwordEnvelope' ->> 'iterations' = '600000'
            and vault -> 'passwordEnvelope' ->> 'salt' ~ '^[A-Za-z0-9_-]{22}

  constraint user_crypto_private_keys_envelope_shape check (
    case
      when jsonb_typeof(encrypted_private_key) <> 'object' then false
      else
        jsonb_object_length(encrypted_private_key) = 4
        and encrypted_private_key ?& array['version', 'algorithm', 'iv', 'ciphertext']
        and encrypted_private_key ->> 'version' = '1'
        and encrypted_private_key ->> 'algorithm' = 'AES-GCM-256'
        and encrypted_private_key ->> 'iv' ~ '^[A-Za-z0-9_-]{16}
);

alter table public.user_crypto_private_keys enable row level security;

revoke all on table public.user_crypto_private_keys from public, anon, authenticated, service_role;
grant select, insert on table public.user_crypto_private_keys to authenticated;
grant update (vault) on table public.user_crypto_private_keys to authenticated;

create policy user_crypto_private_keys_select_own
  on public.user_crypto_private_keys
  for select
  to authenticated
  using ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_insert_own
  on public.user_crypto_private_keys
  for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_update_own_vault
  on public.user_crypto_private_keys
  for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);


create table public.couple_member_public_keys (
  couple_id uuid not null,
  user_id uuid not null,
  key_version smallint not null default 1 check (key_version = 1),
  curve text not null default 'P-256' check (curve = 'P-256'),
  public_key jsonb not null,
  fingerprint char(64) not null,
  created_at timestamptz not null default now(),

  primary key (couple_id, user_id),
  constraint couple_member_public_keys_member_fk
    foreign key (couple_id, user_id)
    references public.couple_members(couple_id, user_id)
    on delete restrict,

  constraint couple_member_public_keys_jwk_shape check (
    case
      when jsonb_typeof(public_key) <> 'object' then false
      else
        jsonb_object_length(public_key) = 4
        and public_key ?& array['kty', 'crv', 'x', 'y']
        and public_key ->> 'kty' = 'EC'
        and public_key ->> 'crv' = 'P-256'
        and public_key ->> 'x' ~ '^[A-Za-z0-9_-]{43}
  constraint couple_member_public_keys_fingerprint_shape
    check (fingerprint ~ '^[A-F0-9]{64}$')
);

alter table public.couple_member_public_keys enable row level security;

revoke all on table public.couple_member_public_keys from public, anon, authenticated, service_role;
grant select, insert on table public.couple_member_public_keys to authenticated;

create policy couple_member_public_keys_select_active_members
  on public.couple_member_public_keys
  for select
  to authenticated
  using ((select private.is_active_couple_member(couple_id)));

create policy couple_member_public_keys_insert_own_active_membership
  on public.couple_member_public_keys
  for insert
  to authenticated
  with check (
    (select auth.uid()) = user_id
    and (select private.is_active_couple_member(couple_id))
  );

commit;

-- Validação obrigatória antes de aplicar:
-- * testar SELECT/INSERT/UPDATE com dois usuários de teste e um usuário sem vínculo;
-- * confirmar que o participante A não lê o cofre do participante B;
-- * confirmar que ambos leem as duas chaves públicas do próprio casal;
-- * confirmar que usuário externo não lê nem insere chave pública;
-- * confirmar que UPDATE de encrypted_private_key e DELETE são negados;
-- * confirmar que update de vault só afeta a própria linha;
-- * executar Supabase Security Advisors após a migração.

            and vault -> 'passwordEnvelope' ->> 'iv' ~ '^[A-Za-z0-9_-]{16}

  constraint user_crypto_private_keys_envelope_shape check (
    jsonb_typeof(encrypted_private_key) = 'object'
    and jsonb_object_length(encrypted_private_key) = 4
    and encrypted_private_key ?& array['version', 'algorithm', 'iv', 'ciphertext']
    and encrypted_private_key ->> 'version' = '1'
    and encrypted_private_key ->> 'algorithm' = 'AES-GCM-256'
    and encrypted_private_key ->> 'iv' ~ '^[A-Za-z0-9_-]{16}$'
    and encrypted_private_key ->> 'ciphertext' ~ '^[A-Za-z0-9_-]{22,}$'
  )
);

alter table public.user_crypto_private_keys enable row level security;

revoke all on table public.user_crypto_private_keys from public, anon, authenticated, service_role;
grant select, insert on table public.user_crypto_private_keys to authenticated;
grant update (vault) on table public.user_crypto_private_keys to authenticated;

create policy user_crypto_private_keys_select_own
  on public.user_crypto_private_keys
  for select
  to authenticated
  using ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_insert_own
  on public.user_crypto_private_keys
  for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_update_own_vault
  on public.user_crypto_private_keys
  for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);


create table public.couple_member_public_keys (
  couple_id uuid not null,
  user_id uuid not null,
  key_version smallint not null default 1 check (key_version = 1),
  curve text not null default 'P-256' check (curve = 'P-256'),
  public_key jsonb not null,
  fingerprint char(64) not null,
  created_at timestamptz not null default now(),

  primary key (couple_id, user_id),
  constraint couple_member_public_keys_member_fk
    foreign key (couple_id, user_id)
    references public.couple_members(couple_id, user_id)
    on delete restrict,

  constraint couple_member_public_keys_jwk_shape check (
    jsonb_typeof(public_key) = 'object'
    and jsonb_object_length(public_key) = 4
    and public_key ?& array['kty', 'crv', 'x', 'y']
    and public_key ->> 'kty' = 'EC'
    and public_key ->> 'crv' = 'P-256'
    and public_key ->> 'x' ~ '^[A-Za-z0-9_-]{43}$'
    and public_key ->> 'y' ~ '^[A-Za-z0-9_-]{43}$'
  ),
  constraint couple_member_public_keys_fingerprint_shape
    check (fingerprint ~ '^[A-F0-9]{64}$')
);

alter table public.couple_member_public_keys enable row level security;

revoke all on table public.couple_member_public_keys from public, anon, authenticated, service_role;
grant select, insert on table public.couple_member_public_keys to authenticated;

create policy couple_member_public_keys_select_active_members
  on public.couple_member_public_keys
  for select
  to authenticated
  using ((select private.is_active_couple_member(couple_id)));

create policy couple_member_public_keys_insert_own_active_membership
  on public.couple_member_public_keys
  for insert
  to authenticated
  with check (
    (select auth.uid()) = user_id
    and (select private.is_active_couple_member(couple_id))
  );

commit;

-- Validação obrigatória antes de aplicar:
-- * testar SELECT/INSERT/UPDATE com dois usuários de teste e um usuário sem vínculo;
-- * confirmar que o participante A não lê o cofre do participante B;
-- * confirmar que ambos leem as duas chaves públicas do próprio casal;
-- * confirmar que usuário externo não lê nem insere chave pública;
-- * confirmar que UPDATE de encrypted_private_key e DELETE são negados;
-- * confirmar que update de vault só afeta a própria linha;
-- * executar Supabase Security Advisors após a migração.

            and vault -> 'passwordEnvelope' ->> 'ciphertext' ~ '^[A-Za-z0-9_-]{64}

  constraint user_crypto_private_keys_envelope_shape check (
    jsonb_typeof(encrypted_private_key) = 'object'
    and jsonb_object_length(encrypted_private_key) = 4
    and encrypted_private_key ?& array['version', 'algorithm', 'iv', 'ciphertext']
    and encrypted_private_key ->> 'version' = '1'
    and encrypted_private_key ->> 'algorithm' = 'AES-GCM-256'
    and encrypted_private_key ->> 'iv' ~ '^[A-Za-z0-9_-]{16}$'
    and encrypted_private_key ->> 'ciphertext' ~ '^[A-Za-z0-9_-]{22,}$'
  )
);

alter table public.user_crypto_private_keys enable row level security;

revoke all on table public.user_crypto_private_keys from public, anon, authenticated, service_role;
grant select, insert on table public.user_crypto_private_keys to authenticated;
grant update (vault) on table public.user_crypto_private_keys to authenticated;

create policy user_crypto_private_keys_select_own
  on public.user_crypto_private_keys
  for select
  to authenticated
  using ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_insert_own
  on public.user_crypto_private_keys
  for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_update_own_vault
  on public.user_crypto_private_keys
  for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);


create table public.couple_member_public_keys (
  couple_id uuid not null,
  user_id uuid not null,
  key_version smallint not null default 1 check (key_version = 1),
  curve text not null default 'P-256' check (curve = 'P-256'),
  public_key jsonb not null,
  fingerprint char(64) not null,
  created_at timestamptz not null default now(),

  primary key (couple_id, user_id),
  constraint couple_member_public_keys_member_fk
    foreign key (couple_id, user_id)
    references public.couple_members(couple_id, user_id)
    on delete restrict,

  constraint couple_member_public_keys_jwk_shape check (
    jsonb_typeof(public_key) = 'object'
    and jsonb_object_length(public_key) = 4
    and public_key ?& array['kty', 'crv', 'x', 'y']
    and public_key ->> 'kty' = 'EC'
    and public_key ->> 'crv' = 'P-256'
    and public_key ->> 'x' ~ '^[A-Za-z0-9_-]{43}$'
    and public_key ->> 'y' ~ '^[A-Za-z0-9_-]{43}$'
  ),
  constraint couple_member_public_keys_fingerprint_shape
    check (fingerprint ~ '^[A-F0-9]{64}$')
);

alter table public.couple_member_public_keys enable row level security;

revoke all on table public.couple_member_public_keys from public, anon, authenticated, service_role;
grant select, insert on table public.couple_member_public_keys to authenticated;

create policy couple_member_public_keys_select_active_members
  on public.couple_member_public_keys
  for select
  to authenticated
  using ((select private.is_active_couple_member(couple_id)));

create policy couple_member_public_keys_insert_own_active_membership
  on public.couple_member_public_keys
  for insert
  to authenticated
  with check (
    (select auth.uid()) = user_id
    and (select private.is_active_couple_member(couple_id))
  );

commit;

-- Validação obrigatória antes de aplicar:
-- * testar SELECT/INSERT/UPDATE com dois usuários de teste e um usuário sem vínculo;
-- * confirmar que o participante A não lê o cofre do participante B;
-- * confirmar que ambos leem as duas chaves públicas do próprio casal;
-- * confirmar que usuário externo não lê nem insere chave pública;
-- * confirmar que UPDATE de encrypted_private_key e DELETE são negados;
-- * confirmar que update de vault só afeta a própria linha;
-- * executar Supabase Security Advisors após a migração.

        end
        and case
          when jsonb_typeof(vault -> 'recoveryEnvelope') <> 'object' then false
          else
            jsonb_object_length(vault -> 'recoveryEnvelope') = 7
            and (vault -> 'recoveryEnvelope') ?& array['version', 'algorithm', 'kdf', 'iterations', 'salt', 'iv', 'ciphertext']
            and vault -> 'recoveryEnvelope' ->> 'version' = '1'
            and vault -> 'recoveryEnvelope' ->> 'algorithm' = 'AES-GCM-256'
            and vault -> 'recoveryEnvelope' ->> 'kdf' = 'PBKDF2-SHA256'
            and vault -> 'recoveryEnvelope' ->> 'iterations' = '600000'
            and vault -> 'recoveryEnvelope' ->> 'salt' ~ '^[A-Za-z0-9_-]{22}

  constraint user_crypto_private_keys_envelope_shape check (
    jsonb_typeof(encrypted_private_key) = 'object'
    and jsonb_object_length(encrypted_private_key) = 4
    and encrypted_private_key ?& array['version', 'algorithm', 'iv', 'ciphertext']
    and encrypted_private_key ->> 'version' = '1'
    and encrypted_private_key ->> 'algorithm' = 'AES-GCM-256'
    and encrypted_private_key ->> 'iv' ~ '^[A-Za-z0-9_-]{16}$'
    and encrypted_private_key ->> 'ciphertext' ~ '^[A-Za-z0-9_-]{22,}$'
  )
);

alter table public.user_crypto_private_keys enable row level security;

revoke all on table public.user_crypto_private_keys from public, anon, authenticated, service_role;
grant select, insert on table public.user_crypto_private_keys to authenticated;
grant update (vault) on table public.user_crypto_private_keys to authenticated;

create policy user_crypto_private_keys_select_own
  on public.user_crypto_private_keys
  for select
  to authenticated
  using ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_insert_own
  on public.user_crypto_private_keys
  for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_update_own_vault
  on public.user_crypto_private_keys
  for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);


create table public.couple_member_public_keys (
  couple_id uuid not null,
  user_id uuid not null,
  key_version smallint not null default 1 check (key_version = 1),
  curve text not null default 'P-256' check (curve = 'P-256'),
  public_key jsonb not null,
  fingerprint char(64) not null,
  created_at timestamptz not null default now(),

  primary key (couple_id, user_id),
  constraint couple_member_public_keys_member_fk
    foreign key (couple_id, user_id)
    references public.couple_members(couple_id, user_id)
    on delete restrict,

  constraint couple_member_public_keys_jwk_shape check (
    jsonb_typeof(public_key) = 'object'
    and jsonb_object_length(public_key) = 4
    and public_key ?& array['kty', 'crv', 'x', 'y']
    and public_key ->> 'kty' = 'EC'
    and public_key ->> 'crv' = 'P-256'
    and public_key ->> 'x' ~ '^[A-Za-z0-9_-]{43}$'
    and public_key ->> 'y' ~ '^[A-Za-z0-9_-]{43}$'
  ),
  constraint couple_member_public_keys_fingerprint_shape
    check (fingerprint ~ '^[A-F0-9]{64}$')
);

alter table public.couple_member_public_keys enable row level security;

revoke all on table public.couple_member_public_keys from public, anon, authenticated, service_role;
grant select, insert on table public.couple_member_public_keys to authenticated;

create policy couple_member_public_keys_select_active_members
  on public.couple_member_public_keys
  for select
  to authenticated
  using ((select private.is_active_couple_member(couple_id)));

create policy couple_member_public_keys_insert_own_active_membership
  on public.couple_member_public_keys
  for insert
  to authenticated
  with check (
    (select auth.uid()) = user_id
    and (select private.is_active_couple_member(couple_id))
  );

commit;

-- Validação obrigatória antes de aplicar:
-- * testar SELECT/INSERT/UPDATE com dois usuários de teste e um usuário sem vínculo;
-- * confirmar que o participante A não lê o cofre do participante B;
-- * confirmar que ambos leem as duas chaves públicas do próprio casal;
-- * confirmar que usuário externo não lê nem insere chave pública;
-- * confirmar que UPDATE de encrypted_private_key e DELETE são negados;
-- * confirmar que update de vault só afeta a própria linha;
-- * executar Supabase Security Advisors após a migração.

            and vault -> 'recoveryEnvelope' ->> 'iv' ~ '^[A-Za-z0-9_-]{16}

  constraint user_crypto_private_keys_envelope_shape check (
    jsonb_typeof(encrypted_private_key) = 'object'
    and jsonb_object_length(encrypted_private_key) = 4
    and encrypted_private_key ?& array['version', 'algorithm', 'iv', 'ciphertext']
    and encrypted_private_key ->> 'version' = '1'
    and encrypted_private_key ->> 'algorithm' = 'AES-GCM-256'
    and encrypted_private_key ->> 'iv' ~ '^[A-Za-z0-9_-]{16}$'
    and encrypted_private_key ->> 'ciphertext' ~ '^[A-Za-z0-9_-]{22,}$'
  )
);

alter table public.user_crypto_private_keys enable row level security;

revoke all on table public.user_crypto_private_keys from public, anon, authenticated, service_role;
grant select, insert on table public.user_crypto_private_keys to authenticated;
grant update (vault) on table public.user_crypto_private_keys to authenticated;

create policy user_crypto_private_keys_select_own
  on public.user_crypto_private_keys
  for select
  to authenticated
  using ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_insert_own
  on public.user_crypto_private_keys
  for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_update_own_vault
  on public.user_crypto_private_keys
  for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);


create table public.couple_member_public_keys (
  couple_id uuid not null,
  user_id uuid not null,
  key_version smallint not null default 1 check (key_version = 1),
  curve text not null default 'P-256' check (curve = 'P-256'),
  public_key jsonb not null,
  fingerprint char(64) not null,
  created_at timestamptz not null default now(),

  primary key (couple_id, user_id),
  constraint couple_member_public_keys_member_fk
    foreign key (couple_id, user_id)
    references public.couple_members(couple_id, user_id)
    on delete restrict,

  constraint couple_member_public_keys_jwk_shape check (
    jsonb_typeof(public_key) = 'object'
    and jsonb_object_length(public_key) = 4
    and public_key ?& array['kty', 'crv', 'x', 'y']
    and public_key ->> 'kty' = 'EC'
    and public_key ->> 'crv' = 'P-256'
    and public_key ->> 'x' ~ '^[A-Za-z0-9_-]{43}$'
    and public_key ->> 'y' ~ '^[A-Za-z0-9_-]{43}$'
  ),
  constraint couple_member_public_keys_fingerprint_shape
    check (fingerprint ~ '^[A-F0-9]{64}$')
);

alter table public.couple_member_public_keys enable row level security;

revoke all on table public.couple_member_public_keys from public, anon, authenticated, service_role;
grant select, insert on table public.couple_member_public_keys to authenticated;

create policy couple_member_public_keys_select_active_members
  on public.couple_member_public_keys
  for select
  to authenticated
  using ((select private.is_active_couple_member(couple_id)));

create policy couple_member_public_keys_insert_own_active_membership
  on public.couple_member_public_keys
  for insert
  to authenticated
  with check (
    (select auth.uid()) = user_id
    and (select private.is_active_couple_member(couple_id))
  );

commit;

-- Validação obrigatória antes de aplicar:
-- * testar SELECT/INSERT/UPDATE com dois usuários de teste e um usuário sem vínculo;
-- * confirmar que o participante A não lê o cofre do participante B;
-- * confirmar que ambos leem as duas chaves públicas do próprio casal;
-- * confirmar que usuário externo não lê nem insere chave pública;
-- * confirmar que UPDATE de encrypted_private_key e DELETE são negados;
-- * confirmar que update de vault só afeta a própria linha;
-- * executar Supabase Security Advisors após a migração.

            and vault -> 'recoveryEnvelope' ->> 'ciphertext' ~ '^[A-Za-z0-9_-]{64}

  constraint user_crypto_private_keys_envelope_shape check (
    jsonb_typeof(encrypted_private_key) = 'object'
    and jsonb_object_length(encrypted_private_key) = 4
    and encrypted_private_key ?& array['version', 'algorithm', 'iv', 'ciphertext']
    and encrypted_private_key ->> 'version' = '1'
    and encrypted_private_key ->> 'algorithm' = 'AES-GCM-256'
    and encrypted_private_key ->> 'iv' ~ '^[A-Za-z0-9_-]{16}$'
    and encrypted_private_key ->> 'ciphertext' ~ '^[A-Za-z0-9_-]{22,}$'
  )
);

alter table public.user_crypto_private_keys enable row level security;

revoke all on table public.user_crypto_private_keys from public, anon, authenticated, service_role;
grant select, insert on table public.user_crypto_private_keys to authenticated;
grant update (vault) on table public.user_crypto_private_keys to authenticated;

create policy user_crypto_private_keys_select_own
  on public.user_crypto_private_keys
  for select
  to authenticated
  using ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_insert_own
  on public.user_crypto_private_keys
  for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_update_own_vault
  on public.user_crypto_private_keys
  for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);


create table public.couple_member_public_keys (
  couple_id uuid not null,
  user_id uuid not null,
  key_version smallint not null default 1 check (key_version = 1),
  curve text not null default 'P-256' check (curve = 'P-256'),
  public_key jsonb not null,
  fingerprint char(64) not null,
  created_at timestamptz not null default now(),

  primary key (couple_id, user_id),
  constraint couple_member_public_keys_member_fk
    foreign key (couple_id, user_id)
    references public.couple_members(couple_id, user_id)
    on delete restrict,

  constraint couple_member_public_keys_jwk_shape check (
    jsonb_typeof(public_key) = 'object'
    and jsonb_object_length(public_key) = 4
    and public_key ?& array['kty', 'crv', 'x', 'y']
    and public_key ->> 'kty' = 'EC'
    and public_key ->> 'crv' = 'P-256'
    and public_key ->> 'x' ~ '^[A-Za-z0-9_-]{43}$'
    and public_key ->> 'y' ~ '^[A-Za-z0-9_-]{43}$'
  ),
  constraint couple_member_public_keys_fingerprint_shape
    check (fingerprint ~ '^[A-F0-9]{64}$')
);

alter table public.couple_member_public_keys enable row level security;

revoke all on table public.couple_member_public_keys from public, anon, authenticated, service_role;
grant select, insert on table public.couple_member_public_keys to authenticated;

create policy couple_member_public_keys_select_active_members
  on public.couple_member_public_keys
  for select
  to authenticated
  using ((select private.is_active_couple_member(couple_id)));

create policy couple_member_public_keys_insert_own_active_membership
  on public.couple_member_public_keys
  for insert
  to authenticated
  with check (
    (select auth.uid()) = user_id
    and (select private.is_active_couple_member(couple_id))
  );

commit;

-- Validação obrigatória antes de aplicar:
-- * testar SELECT/INSERT/UPDATE com dois usuários de teste e um usuário sem vínculo;
-- * confirmar que o participante A não lê o cofre do participante B;
-- * confirmar que ambos leem as duas chaves públicas do próprio casal;
-- * confirmar que usuário externo não lê nem insere chave pública;
-- * confirmar que UPDATE de encrypted_private_key e DELETE são negados;
-- * confirmar que update de vault só afeta a própria linha;
-- * executar Supabase Security Advisors após a migração.

        end
    end
  ),

  constraint user_crypto_private_keys_envelope_shape check (
    jsonb_typeof(encrypted_private_key) = 'object'
    and jsonb_object_length(encrypted_private_key) = 4
    and encrypted_private_key ?& array['version', 'algorithm', 'iv', 'ciphertext']
    and encrypted_private_key ->> 'version' = '1'
    and encrypted_private_key ->> 'algorithm' = 'AES-GCM-256'
    and encrypted_private_key ->> 'iv' ~ '^[A-Za-z0-9_-]{16}$'
    and encrypted_private_key ->> 'ciphertext' ~ '^[A-Za-z0-9_-]{22,}$'
  )
);

alter table public.user_crypto_private_keys enable row level security;

revoke all on table public.user_crypto_private_keys from public, anon, authenticated, service_role;
grant select, insert on table public.user_crypto_private_keys to authenticated;
grant update (vault) on table public.user_crypto_private_keys to authenticated;

create policy user_crypto_private_keys_select_own
  on public.user_crypto_private_keys
  for select
  to authenticated
  using ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_insert_own
  on public.user_crypto_private_keys
  for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_update_own_vault
  on public.user_crypto_private_keys
  for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);


create table public.couple_member_public_keys (
  couple_id uuid not null,
  user_id uuid not null,
  key_version smallint not null default 1 check (key_version = 1),
  curve text not null default 'P-256' check (curve = 'P-256'),
  public_key jsonb not null,
  fingerprint char(64) not null,
  created_at timestamptz not null default now(),

  primary key (couple_id, user_id),
  constraint couple_member_public_keys_member_fk
    foreign key (couple_id, user_id)
    references public.couple_members(couple_id, user_id)
    on delete restrict,

  constraint couple_member_public_keys_jwk_shape check (
    jsonb_typeof(public_key) = 'object'
    and jsonb_object_length(public_key) = 4
    and public_key ?& array['kty', 'crv', 'x', 'y']
    and public_key ->> 'kty' = 'EC'
    and public_key ->> 'crv' = 'P-256'
    and public_key ->> 'x' ~ '^[A-Za-z0-9_-]{43}$'
    and public_key ->> 'y' ~ '^[A-Za-z0-9_-]{43}$'
  ),
  constraint couple_member_public_keys_fingerprint_shape
    check (fingerprint ~ '^[A-F0-9]{64}$')
);

alter table public.couple_member_public_keys enable row level security;

revoke all on table public.couple_member_public_keys from public, anon, authenticated, service_role;
grant select, insert on table public.couple_member_public_keys to authenticated;

create policy couple_member_public_keys_select_active_members
  on public.couple_member_public_keys
  for select
  to authenticated
  using ((select private.is_active_couple_member(couple_id)));

create policy couple_member_public_keys_insert_own_active_membership
  on public.couple_member_public_keys
  for insert
  to authenticated
  with check (
    (select auth.uid()) = user_id
    and (select private.is_active_couple_member(couple_id))
  );

commit;

-- Validação obrigatória antes de aplicar:
-- * testar SELECT/INSERT/UPDATE com dois usuários de teste e um usuário sem vínculo;
-- * confirmar que o participante A não lê o cofre do participante B;
-- * confirmar que ambos leem as duas chaves públicas do próprio casal;
-- * confirmar que usuário externo não lê nem insere chave pública;
-- * confirmar que UPDATE de encrypted_private_key e DELETE são negados;
-- * confirmar que update de vault só afeta a própria linha;
-- * executar Supabase Security Advisors após a migração.

        and encrypted_private_key ->> 'ciphertext' ~ '^[A-Za-z0-9_-]{22,}
);

alter table public.user_crypto_private_keys enable row level security;

revoke all on table public.user_crypto_private_keys from public, anon, authenticated, service_role;
grant select, insert on table public.user_crypto_private_keys to authenticated;
grant update (vault) on table public.user_crypto_private_keys to authenticated;

create policy user_crypto_private_keys_select_own
  on public.user_crypto_private_keys
  for select
  to authenticated
  using ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_insert_own
  on public.user_crypto_private_keys
  for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_update_own_vault
  on public.user_crypto_private_keys
  for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);


create table public.couple_member_public_keys (
  couple_id uuid not null,
  user_id uuid not null,
  key_version smallint not null default 1 check (key_version = 1),
  curve text not null default 'P-256' check (curve = 'P-256'),
  public_key jsonb not null,
  fingerprint char(64) not null,
  created_at timestamptz not null default now(),

  primary key (couple_id, user_id),
  constraint couple_member_public_keys_member_fk
    foreign key (couple_id, user_id)
    references public.couple_members(couple_id, user_id)
    on delete restrict,

  constraint couple_member_public_keys_jwk_shape check (
    jsonb_typeof(public_key) = 'object'
    and jsonb_object_length(public_key) = 4
    and public_key ?& array['kty', 'crv', 'x', 'y']
    and public_key ->> 'kty' = 'EC'
    and public_key ->> 'crv' = 'P-256'
    and public_key ->> 'x' ~ '^[A-Za-z0-9_-]{43}$'
    and public_key ->> 'y' ~ '^[A-Za-z0-9_-]{43}$'
  ),
  constraint couple_member_public_keys_fingerprint_shape
    check (fingerprint ~ '^[A-F0-9]{64}$')
);

alter table public.couple_member_public_keys enable row level security;

revoke all on table public.couple_member_public_keys from public, anon, authenticated, service_role;
grant select, insert on table public.couple_member_public_keys to authenticated;

create policy couple_member_public_keys_select_active_members
  on public.couple_member_public_keys
  for select
  to authenticated
  using ((select private.is_active_couple_member(couple_id)));

create policy couple_member_public_keys_insert_own_active_membership
  on public.couple_member_public_keys
  for insert
  to authenticated
  with check (
    (select auth.uid()) = user_id
    and (select private.is_active_couple_member(couple_id))
  );

commit;

-- Validação obrigatória antes de aplicar:
-- * testar SELECT/INSERT/UPDATE com dois usuários de teste e um usuário sem vínculo;
-- * confirmar que o participante A não lê o cofre do participante B;
-- * confirmar que ambos leem as duas chaves públicas do próprio casal;
-- * confirmar que usuário externo não lê nem insere chave pública;
-- * confirmar que UPDATE de encrypted_private_key e DELETE são negados;
-- * confirmar que update de vault só afeta a própria linha;
-- * executar Supabase Security Advisors após a migração.

            and vault -> 'passwordEnvelope' ->> 'iv' ~ '^[A-Za-z0-9_-]{16}

  constraint user_crypto_private_keys_envelope_shape check (
    jsonb_typeof(encrypted_private_key) = 'object'
    and jsonb_object_length(encrypted_private_key) = 4
    and encrypted_private_key ?& array['version', 'algorithm', 'iv', 'ciphertext']
    and encrypted_private_key ->> 'version' = '1'
    and encrypted_private_key ->> 'algorithm' = 'AES-GCM-256'
    and encrypted_private_key ->> 'iv' ~ '^[A-Za-z0-9_-]{16}$'
    and encrypted_private_key ->> 'ciphertext' ~ '^[A-Za-z0-9_-]{22,}$'
  )
);

alter table public.user_crypto_private_keys enable row level security;

revoke all on table public.user_crypto_private_keys from public, anon, authenticated, service_role;
grant select, insert on table public.user_crypto_private_keys to authenticated;
grant update (vault) on table public.user_crypto_private_keys to authenticated;

create policy user_crypto_private_keys_select_own
  on public.user_crypto_private_keys
  for select
  to authenticated
  using ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_insert_own
  on public.user_crypto_private_keys
  for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_update_own_vault
  on public.user_crypto_private_keys
  for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);


create table public.couple_member_public_keys (
  couple_id uuid not null,
  user_id uuid not null,
  key_version smallint not null default 1 check (key_version = 1),
  curve text not null default 'P-256' check (curve = 'P-256'),
  public_key jsonb not null,
  fingerprint char(64) not null,
  created_at timestamptz not null default now(),

  primary key (couple_id, user_id),
  constraint couple_member_public_keys_member_fk
    foreign key (couple_id, user_id)
    references public.couple_members(couple_id, user_id)
    on delete restrict,

  constraint couple_member_public_keys_jwk_shape check (
    jsonb_typeof(public_key) = 'object'
    and jsonb_object_length(public_key) = 4
    and public_key ?& array['kty', 'crv', 'x', 'y']
    and public_key ->> 'kty' = 'EC'
    and public_key ->> 'crv' = 'P-256'
    and public_key ->> 'x' ~ '^[A-Za-z0-9_-]{43}$'
    and public_key ->> 'y' ~ '^[A-Za-z0-9_-]{43}$'
  ),
  constraint couple_member_public_keys_fingerprint_shape
    check (fingerprint ~ '^[A-F0-9]{64}$')
);

alter table public.couple_member_public_keys enable row level security;

revoke all on table public.couple_member_public_keys from public, anon, authenticated, service_role;
grant select, insert on table public.couple_member_public_keys to authenticated;

create policy couple_member_public_keys_select_active_members
  on public.couple_member_public_keys
  for select
  to authenticated
  using ((select private.is_active_couple_member(couple_id)));

create policy couple_member_public_keys_insert_own_active_membership
  on public.couple_member_public_keys
  for insert
  to authenticated
  with check (
    (select auth.uid()) = user_id
    and (select private.is_active_couple_member(couple_id))
  );

commit;

-- Validação obrigatória antes de aplicar:
-- * testar SELECT/INSERT/UPDATE com dois usuários de teste e um usuário sem vínculo;
-- * confirmar que o participante A não lê o cofre do participante B;
-- * confirmar que ambos leem as duas chaves públicas do próprio casal;
-- * confirmar que usuário externo não lê nem insere chave pública;
-- * confirmar que UPDATE de encrypted_private_key e DELETE são negados;
-- * confirmar que update de vault só afeta a própria linha;
-- * executar Supabase Security Advisors após a migração.

            and vault -> 'passwordEnvelope' ->> 'ciphertext' ~ '^[A-Za-z0-9_-]{64}

  constraint user_crypto_private_keys_envelope_shape check (
    jsonb_typeof(encrypted_private_key) = 'object'
    and jsonb_object_length(encrypted_private_key) = 4
    and encrypted_private_key ?& array['version', 'algorithm', 'iv', 'ciphertext']
    and encrypted_private_key ->> 'version' = '1'
    and encrypted_private_key ->> 'algorithm' = 'AES-GCM-256'
    and encrypted_private_key ->> 'iv' ~ '^[A-Za-z0-9_-]{16}$'
    and encrypted_private_key ->> 'ciphertext' ~ '^[A-Za-z0-9_-]{22,}$'
  )
);

alter table public.user_crypto_private_keys enable row level security;

revoke all on table public.user_crypto_private_keys from public, anon, authenticated, service_role;
grant select, insert on table public.user_crypto_private_keys to authenticated;
grant update (vault) on table public.user_crypto_private_keys to authenticated;

create policy user_crypto_private_keys_select_own
  on public.user_crypto_private_keys
  for select
  to authenticated
  using ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_insert_own
  on public.user_crypto_private_keys
  for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_update_own_vault
  on public.user_crypto_private_keys
  for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);


create table public.couple_member_public_keys (
  couple_id uuid not null,
  user_id uuid not null,
  key_version smallint not null default 1 check (key_version = 1),
  curve text not null default 'P-256' check (curve = 'P-256'),
  public_key jsonb not null,
  fingerprint char(64) not null,
  created_at timestamptz not null default now(),

  primary key (couple_id, user_id),
  constraint couple_member_public_keys_member_fk
    foreign key (couple_id, user_id)
    references public.couple_members(couple_id, user_id)
    on delete restrict,

  constraint couple_member_public_keys_jwk_shape check (
    jsonb_typeof(public_key) = 'object'
    and jsonb_object_length(public_key) = 4
    and public_key ?& array['kty', 'crv', 'x', 'y']
    and public_key ->> 'kty' = 'EC'
    and public_key ->> 'crv' = 'P-256'
    and public_key ->> 'x' ~ '^[A-Za-z0-9_-]{43}$'
    and public_key ->> 'y' ~ '^[A-Za-z0-9_-]{43}$'
  ),
  constraint couple_member_public_keys_fingerprint_shape
    check (fingerprint ~ '^[A-F0-9]{64}$')
);

alter table public.couple_member_public_keys enable row level security;

revoke all on table public.couple_member_public_keys from public, anon, authenticated, service_role;
grant select, insert on table public.couple_member_public_keys to authenticated;

create policy couple_member_public_keys_select_active_members
  on public.couple_member_public_keys
  for select
  to authenticated
  using ((select private.is_active_couple_member(couple_id)));

create policy couple_member_public_keys_insert_own_active_membership
  on public.couple_member_public_keys
  for insert
  to authenticated
  with check (
    (select auth.uid()) = user_id
    and (select private.is_active_couple_member(couple_id))
  );

commit;

-- Validação obrigatória antes de aplicar:
-- * testar SELECT/INSERT/UPDATE com dois usuários de teste e um usuário sem vínculo;
-- * confirmar que o participante A não lê o cofre do participante B;
-- * confirmar que ambos leem as duas chaves públicas do próprio casal;
-- * confirmar que usuário externo não lê nem insere chave pública;
-- * confirmar que UPDATE de encrypted_private_key e DELETE são negados;
-- * confirmar que update de vault só afeta a própria linha;
-- * executar Supabase Security Advisors após a migração.

        end
        and case
          when jsonb_typeof(vault -> 'recoveryEnvelope') <> 'object' then false
          else
            jsonb_object_length(vault -> 'recoveryEnvelope') = 7
            and (vault -> 'recoveryEnvelope') ?& array['version', 'algorithm', 'kdf', 'iterations', 'salt', 'iv', 'ciphertext']
            and vault -> 'recoveryEnvelope' ->> 'version' = '1'
            and vault -> 'recoveryEnvelope' ->> 'algorithm' = 'AES-GCM-256'
            and vault -> 'recoveryEnvelope' ->> 'kdf' = 'PBKDF2-SHA256'
            and vault -> 'recoveryEnvelope' ->> 'iterations' = '600000'
            and vault -> 'recoveryEnvelope' ->> 'salt' ~ '^[A-Za-z0-9_-]{22}

  constraint user_crypto_private_keys_envelope_shape check (
    jsonb_typeof(encrypted_private_key) = 'object'
    and jsonb_object_length(encrypted_private_key) = 4
    and encrypted_private_key ?& array['version', 'algorithm', 'iv', 'ciphertext']
    and encrypted_private_key ->> 'version' = '1'
    and encrypted_private_key ->> 'algorithm' = 'AES-GCM-256'
    and encrypted_private_key ->> 'iv' ~ '^[A-Za-z0-9_-]{16}$'
    and encrypted_private_key ->> 'ciphertext' ~ '^[A-Za-z0-9_-]{22,}$'
  )
);

alter table public.user_crypto_private_keys enable row level security;

revoke all on table public.user_crypto_private_keys from public, anon, authenticated, service_role;
grant select, insert on table public.user_crypto_private_keys to authenticated;
grant update (vault) on table public.user_crypto_private_keys to authenticated;

create policy user_crypto_private_keys_select_own
  on public.user_crypto_private_keys
  for select
  to authenticated
  using ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_insert_own
  on public.user_crypto_private_keys
  for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_update_own_vault
  on public.user_crypto_private_keys
  for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);


create table public.couple_member_public_keys (
  couple_id uuid not null,
  user_id uuid not null,
  key_version smallint not null default 1 check (key_version = 1),
  curve text not null default 'P-256' check (curve = 'P-256'),
  public_key jsonb not null,
  fingerprint char(64) not null,
  created_at timestamptz not null default now(),

  primary key (couple_id, user_id),
  constraint couple_member_public_keys_member_fk
    foreign key (couple_id, user_id)
    references public.couple_members(couple_id, user_id)
    on delete restrict,

  constraint couple_member_public_keys_jwk_shape check (
    jsonb_typeof(public_key) = 'object'
    and jsonb_object_length(public_key) = 4
    and public_key ?& array['kty', 'crv', 'x', 'y']
    and public_key ->> 'kty' = 'EC'
    and public_key ->> 'crv' = 'P-256'
    and public_key ->> 'x' ~ '^[A-Za-z0-9_-]{43}$'
    and public_key ->> 'y' ~ '^[A-Za-z0-9_-]{43}$'
  ),
  constraint couple_member_public_keys_fingerprint_shape
    check (fingerprint ~ '^[A-F0-9]{64}$')
);

alter table public.couple_member_public_keys enable row level security;

revoke all on table public.couple_member_public_keys from public, anon, authenticated, service_role;
grant select, insert on table public.couple_member_public_keys to authenticated;

create policy couple_member_public_keys_select_active_members
  on public.couple_member_public_keys
  for select
  to authenticated
  using ((select private.is_active_couple_member(couple_id)));

create policy couple_member_public_keys_insert_own_active_membership
  on public.couple_member_public_keys
  for insert
  to authenticated
  with check (
    (select auth.uid()) = user_id
    and (select private.is_active_couple_member(couple_id))
  );

commit;

-- Validação obrigatória antes de aplicar:
-- * testar SELECT/INSERT/UPDATE com dois usuários de teste e um usuário sem vínculo;
-- * confirmar que o participante A não lê o cofre do participante B;
-- * confirmar que ambos leem as duas chaves públicas do próprio casal;
-- * confirmar que usuário externo não lê nem insere chave pública;
-- * confirmar que UPDATE de encrypted_private_key e DELETE são negados;
-- * confirmar que update de vault só afeta a própria linha;
-- * executar Supabase Security Advisors após a migração.

            and vault -> 'recoveryEnvelope' ->> 'iv' ~ '^[A-Za-z0-9_-]{16}

  constraint user_crypto_private_keys_envelope_shape check (
    jsonb_typeof(encrypted_private_key) = 'object'
    and jsonb_object_length(encrypted_private_key) = 4
    and encrypted_private_key ?& array['version', 'algorithm', 'iv', 'ciphertext']
    and encrypted_private_key ->> 'version' = '1'
    and encrypted_private_key ->> 'algorithm' = 'AES-GCM-256'
    and encrypted_private_key ->> 'iv' ~ '^[A-Za-z0-9_-]{16}$'
    and encrypted_private_key ->> 'ciphertext' ~ '^[A-Za-z0-9_-]{22,}$'
  )
);

alter table public.user_crypto_private_keys enable row level security;

revoke all on table public.user_crypto_private_keys from public, anon, authenticated, service_role;
grant select, insert on table public.user_crypto_private_keys to authenticated;
grant update (vault) on table public.user_crypto_private_keys to authenticated;

create policy user_crypto_private_keys_select_own
  on public.user_crypto_private_keys
  for select
  to authenticated
  using ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_insert_own
  on public.user_crypto_private_keys
  for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_update_own_vault
  on public.user_crypto_private_keys
  for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);


create table public.couple_member_public_keys (
  couple_id uuid not null,
  user_id uuid not null,
  key_version smallint not null default 1 check (key_version = 1),
  curve text not null default 'P-256' check (curve = 'P-256'),
  public_key jsonb not null,
  fingerprint char(64) not null,
  created_at timestamptz not null default now(),

  primary key (couple_id, user_id),
  constraint couple_member_public_keys_member_fk
    foreign key (couple_id, user_id)
    references public.couple_members(couple_id, user_id)
    on delete restrict,

  constraint couple_member_public_keys_jwk_shape check (
    jsonb_typeof(public_key) = 'object'
    and jsonb_object_length(public_key) = 4
    and public_key ?& array['kty', 'crv', 'x', 'y']
    and public_key ->> 'kty' = 'EC'
    and public_key ->> 'crv' = 'P-256'
    and public_key ->> 'x' ~ '^[A-Za-z0-9_-]{43}$'
    and public_key ->> 'y' ~ '^[A-Za-z0-9_-]{43}$'
  ),
  constraint couple_member_public_keys_fingerprint_shape
    check (fingerprint ~ '^[A-F0-9]{64}$')
);

alter table public.couple_member_public_keys enable row level security;

revoke all on table public.couple_member_public_keys from public, anon, authenticated, service_role;
grant select, insert on table public.couple_member_public_keys to authenticated;

create policy couple_member_public_keys_select_active_members
  on public.couple_member_public_keys
  for select
  to authenticated
  using ((select private.is_active_couple_member(couple_id)));

create policy couple_member_public_keys_insert_own_active_membership
  on public.couple_member_public_keys
  for insert
  to authenticated
  with check (
    (select auth.uid()) = user_id
    and (select private.is_active_couple_member(couple_id))
  );

commit;

-- Validação obrigatória antes de aplicar:
-- * testar SELECT/INSERT/UPDATE com dois usuários de teste e um usuário sem vínculo;
-- * confirmar que o participante A não lê o cofre do participante B;
-- * confirmar que ambos leem as duas chaves públicas do próprio casal;
-- * confirmar que usuário externo não lê nem insere chave pública;
-- * confirmar que UPDATE de encrypted_private_key e DELETE são negados;
-- * confirmar que update de vault só afeta a própria linha;
-- * executar Supabase Security Advisors após a migração.

            and vault -> 'recoveryEnvelope' ->> 'ciphertext' ~ '^[A-Za-z0-9_-]{64}

  constraint user_crypto_private_keys_envelope_shape check (
    jsonb_typeof(encrypted_private_key) = 'object'
    and jsonb_object_length(encrypted_private_key) = 4
    and encrypted_private_key ?& array['version', 'algorithm', 'iv', 'ciphertext']
    and encrypted_private_key ->> 'version' = '1'
    and encrypted_private_key ->> 'algorithm' = 'AES-GCM-256'
    and encrypted_private_key ->> 'iv' ~ '^[A-Za-z0-9_-]{16}$'
    and encrypted_private_key ->> 'ciphertext' ~ '^[A-Za-z0-9_-]{22,}$'
  )
);

alter table public.user_crypto_private_keys enable row level security;

revoke all on table public.user_crypto_private_keys from public, anon, authenticated, service_role;
grant select, insert on table public.user_crypto_private_keys to authenticated;
grant update (vault) on table public.user_crypto_private_keys to authenticated;

create policy user_crypto_private_keys_select_own
  on public.user_crypto_private_keys
  for select
  to authenticated
  using ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_insert_own
  on public.user_crypto_private_keys
  for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_update_own_vault
  on public.user_crypto_private_keys
  for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);


create table public.couple_member_public_keys (
  couple_id uuid not null,
  user_id uuid not null,
  key_version smallint not null default 1 check (key_version = 1),
  curve text not null default 'P-256' check (curve = 'P-256'),
  public_key jsonb not null,
  fingerprint char(64) not null,
  created_at timestamptz not null default now(),

  primary key (couple_id, user_id),
  constraint couple_member_public_keys_member_fk
    foreign key (couple_id, user_id)
    references public.couple_members(couple_id, user_id)
    on delete restrict,

  constraint couple_member_public_keys_jwk_shape check (
    jsonb_typeof(public_key) = 'object'
    and jsonb_object_length(public_key) = 4
    and public_key ?& array['kty', 'crv', 'x', 'y']
    and public_key ->> 'kty' = 'EC'
    and public_key ->> 'crv' = 'P-256'
    and public_key ->> 'x' ~ '^[A-Za-z0-9_-]{43}$'
    and public_key ->> 'y' ~ '^[A-Za-z0-9_-]{43}$'
  ),
  constraint couple_member_public_keys_fingerprint_shape
    check (fingerprint ~ '^[A-F0-9]{64}$')
);

alter table public.couple_member_public_keys enable row level security;

revoke all on table public.couple_member_public_keys from public, anon, authenticated, service_role;
grant select, insert on table public.couple_member_public_keys to authenticated;

create policy couple_member_public_keys_select_active_members
  on public.couple_member_public_keys
  for select
  to authenticated
  using ((select private.is_active_couple_member(couple_id)));

create policy couple_member_public_keys_insert_own_active_membership
  on public.couple_member_public_keys
  for insert
  to authenticated
  with check (
    (select auth.uid()) = user_id
    and (select private.is_active_couple_member(couple_id))
  );

commit;

-- Validação obrigatória antes de aplicar:
-- * testar SELECT/INSERT/UPDATE com dois usuários de teste e um usuário sem vínculo;
-- * confirmar que o participante A não lê o cofre do participante B;
-- * confirmar que ambos leem as duas chaves públicas do próprio casal;
-- * confirmar que usuário externo não lê nem insere chave pública;
-- * confirmar que UPDATE de encrypted_private_key e DELETE são negados;
-- * confirmar que update de vault só afeta a própria linha;
-- * executar Supabase Security Advisors após a migração.

        end
    end
  ),

  constraint user_crypto_private_keys_envelope_shape check (
    jsonb_typeof(encrypted_private_key) = 'object'
    and jsonb_object_length(encrypted_private_key) = 4
    and encrypted_private_key ?& array['version', 'algorithm', 'iv', 'ciphertext']
    and encrypted_private_key ->> 'version' = '1'
    and encrypted_private_key ->> 'algorithm' = 'AES-GCM-256'
    and encrypted_private_key ->> 'iv' ~ '^[A-Za-z0-9_-]{16}$'
    and encrypted_private_key ->> 'ciphertext' ~ '^[A-Za-z0-9_-]{22,}$'
  )
);

alter table public.user_crypto_private_keys enable row level security;

revoke all on table public.user_crypto_private_keys from public, anon, authenticated, service_role;
grant select, insert on table public.user_crypto_private_keys to authenticated;
grant update (vault) on table public.user_crypto_private_keys to authenticated;

create policy user_crypto_private_keys_select_own
  on public.user_crypto_private_keys
  for select
  to authenticated
  using ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_insert_own
  on public.user_crypto_private_keys
  for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_update_own_vault
  on public.user_crypto_private_keys
  for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);


create table public.couple_member_public_keys (
  couple_id uuid not null,
  user_id uuid not null,
  key_version smallint not null default 1 check (key_version = 1),
  curve text not null default 'P-256' check (curve = 'P-256'),
  public_key jsonb not null,
  fingerprint char(64) not null,
  created_at timestamptz not null default now(),

  primary key (couple_id, user_id),
  constraint couple_member_public_keys_member_fk
    foreign key (couple_id, user_id)
    references public.couple_members(couple_id, user_id)
    on delete restrict,

  constraint couple_member_public_keys_jwk_shape check (
    jsonb_typeof(public_key) = 'object'
    and jsonb_object_length(public_key) = 4
    and public_key ?& array['kty', 'crv', 'x', 'y']
    and public_key ->> 'kty' = 'EC'
    and public_key ->> 'crv' = 'P-256'
    and public_key ->> 'x' ~ '^[A-Za-z0-9_-]{43}$'
    and public_key ->> 'y' ~ '^[A-Za-z0-9_-]{43}$'
  ),
  constraint couple_member_public_keys_fingerprint_shape
    check (fingerprint ~ '^[A-F0-9]{64}$')
);

alter table public.couple_member_public_keys enable row level security;

revoke all on table public.couple_member_public_keys from public, anon, authenticated, service_role;
grant select, insert on table public.couple_member_public_keys to authenticated;

create policy couple_member_public_keys_select_active_members
  on public.couple_member_public_keys
  for select
  to authenticated
  using ((select private.is_active_couple_member(couple_id)));

create policy couple_member_public_keys_insert_own_active_membership
  on public.couple_member_public_keys
  for insert
  to authenticated
  with check (
    (select auth.uid()) = user_id
    and (select private.is_active_couple_member(couple_id))
  );

commit;

-- Validação obrigatória antes de aplicar:
-- * testar SELECT/INSERT/UPDATE com dois usuários de teste e um usuário sem vínculo;
-- * confirmar que o participante A não lê o cofre do participante B;
-- * confirmar que ambos leem as duas chaves públicas do próprio casal;
-- * confirmar que usuário externo não lê nem insere chave pública;
-- * confirmar que UPDATE de encrypted_private_key e DELETE são negados;
-- * confirmar que update de vault só afeta a própria linha;
-- * executar Supabase Security Advisors após a migração.

    end
  )
);

alter table public.user_crypto_private_keys enable row level security;

revoke all on table public.user_crypto_private_keys from public, anon, authenticated, service_role;
grant select, insert on table public.user_crypto_private_keys to authenticated;
grant update (vault) on table public.user_crypto_private_keys to authenticated;

create policy user_crypto_private_keys_select_own
  on public.user_crypto_private_keys
  for select
  to authenticated
  using ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_insert_own
  on public.user_crypto_private_keys
  for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_update_own_vault
  on public.user_crypto_private_keys
  for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);


create table public.couple_member_public_keys (
  couple_id uuid not null,
  user_id uuid not null,
  key_version smallint not null default 1 check (key_version = 1),
  curve text not null default 'P-256' check (curve = 'P-256'),
  public_key jsonb not null,
  fingerprint char(64) not null,
  created_at timestamptz not null default now(),

  primary key (couple_id, user_id),
  constraint couple_member_public_keys_member_fk
    foreign key (couple_id, user_id)
    references public.couple_members(couple_id, user_id)
    on delete restrict,

  constraint couple_member_public_keys_jwk_shape check (
    jsonb_typeof(public_key) = 'object'
    and jsonb_object_length(public_key) = 4
    and public_key ?& array['kty', 'crv', 'x', 'y']
    and public_key ->> 'kty' = 'EC'
    and public_key ->> 'crv' = 'P-256'
    and public_key ->> 'x' ~ '^[A-Za-z0-9_-]{43}$'
    and public_key ->> 'y' ~ '^[A-Za-z0-9_-]{43}$'
  ),
  constraint couple_member_public_keys_fingerprint_shape
    check (fingerprint ~ '^[A-F0-9]{64}$')
);

alter table public.couple_member_public_keys enable row level security;

revoke all on table public.couple_member_public_keys from public, anon, authenticated, service_role;
grant select, insert on table public.couple_member_public_keys to authenticated;

create policy couple_member_public_keys_select_active_members
  on public.couple_member_public_keys
  for select
  to authenticated
  using ((select private.is_active_couple_member(couple_id)));

create policy couple_member_public_keys_insert_own_active_membership
  on public.couple_member_public_keys
  for insert
  to authenticated
  with check (
    (select auth.uid()) = user_id
    and (select private.is_active_couple_member(couple_id))
  );

commit;

-- Validação obrigatória antes de aplicar:
-- * testar SELECT/INSERT/UPDATE com dois usuários de teste e um usuário sem vínculo;
-- * confirmar que o participante A não lê o cofre do participante B;
-- * confirmar que ambos leem as duas chaves públicas do próprio casal;
-- * confirmar que usuário externo não lê nem insere chave pública;
-- * confirmar que UPDATE de encrypted_private_key e DELETE são negados;
-- * confirmar que update de vault só afeta a própria linha;
-- * executar Supabase Security Advisors após a migração.

            and vault -> 'passwordEnvelope' ->> 'iv' ~ '^[A-Za-z0-9_-]{16}

  constraint user_crypto_private_keys_envelope_shape check (
    jsonb_typeof(encrypted_private_key) = 'object'
    and jsonb_object_length(encrypted_private_key) = 4
    and encrypted_private_key ?& array['version', 'algorithm', 'iv', 'ciphertext']
    and encrypted_private_key ->> 'version' = '1'
    and encrypted_private_key ->> 'algorithm' = 'AES-GCM-256'
    and encrypted_private_key ->> 'iv' ~ '^[A-Za-z0-9_-]{16}$'
    and encrypted_private_key ->> 'ciphertext' ~ '^[A-Za-z0-9_-]{22,}$'
  )
);

alter table public.user_crypto_private_keys enable row level security;

revoke all on table public.user_crypto_private_keys from public, anon, authenticated, service_role;
grant select, insert on table public.user_crypto_private_keys to authenticated;
grant update (vault) on table public.user_crypto_private_keys to authenticated;

create policy user_crypto_private_keys_select_own
  on public.user_crypto_private_keys
  for select
  to authenticated
  using ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_insert_own
  on public.user_crypto_private_keys
  for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_update_own_vault
  on public.user_crypto_private_keys
  for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);


create table public.couple_member_public_keys (
  couple_id uuid not null,
  user_id uuid not null,
  key_version smallint not null default 1 check (key_version = 1),
  curve text not null default 'P-256' check (curve = 'P-256'),
  public_key jsonb not null,
  fingerprint char(64) not null,
  created_at timestamptz not null default now(),

  primary key (couple_id, user_id),
  constraint couple_member_public_keys_member_fk
    foreign key (couple_id, user_id)
    references public.couple_members(couple_id, user_id)
    on delete restrict,

  constraint couple_member_public_keys_jwk_shape check (
    jsonb_typeof(public_key) = 'object'
    and jsonb_object_length(public_key) = 4
    and public_key ?& array['kty', 'crv', 'x', 'y']
    and public_key ->> 'kty' = 'EC'
    and public_key ->> 'crv' = 'P-256'
    and public_key ->> 'x' ~ '^[A-Za-z0-9_-]{43}$'
    and public_key ->> 'y' ~ '^[A-Za-z0-9_-]{43}$'
  ),
  constraint couple_member_public_keys_fingerprint_shape
    check (fingerprint ~ '^[A-F0-9]{64}$')
);

alter table public.couple_member_public_keys enable row level security;

revoke all on table public.couple_member_public_keys from public, anon, authenticated, service_role;
grant select, insert on table public.couple_member_public_keys to authenticated;

create policy couple_member_public_keys_select_active_members
  on public.couple_member_public_keys
  for select
  to authenticated
  using ((select private.is_active_couple_member(couple_id)));

create policy couple_member_public_keys_insert_own_active_membership
  on public.couple_member_public_keys
  for insert
  to authenticated
  with check (
    (select auth.uid()) = user_id
    and (select private.is_active_couple_member(couple_id))
  );

commit;

-- Validação obrigatória antes de aplicar:
-- * testar SELECT/INSERT/UPDATE com dois usuários de teste e um usuário sem vínculo;
-- * confirmar que o participante A não lê o cofre do participante B;
-- * confirmar que ambos leem as duas chaves públicas do próprio casal;
-- * confirmar que usuário externo não lê nem insere chave pública;
-- * confirmar que UPDATE de encrypted_private_key e DELETE são negados;
-- * confirmar que update de vault só afeta a própria linha;
-- * executar Supabase Security Advisors após a migração.

            and vault -> 'passwordEnvelope' ->> 'ciphertext' ~ '^[A-Za-z0-9_-]{64}

  constraint user_crypto_private_keys_envelope_shape check (
    jsonb_typeof(encrypted_private_key) = 'object'
    and jsonb_object_length(encrypted_private_key) = 4
    and encrypted_private_key ?& array['version', 'algorithm', 'iv', 'ciphertext']
    and encrypted_private_key ->> 'version' = '1'
    and encrypted_private_key ->> 'algorithm' = 'AES-GCM-256'
    and encrypted_private_key ->> 'iv' ~ '^[A-Za-z0-9_-]{16}$'
    and encrypted_private_key ->> 'ciphertext' ~ '^[A-Za-z0-9_-]{22,}$'
  )
);

alter table public.user_crypto_private_keys enable row level security;

revoke all on table public.user_crypto_private_keys from public, anon, authenticated, service_role;
grant select, insert on table public.user_crypto_private_keys to authenticated;
grant update (vault) on table public.user_crypto_private_keys to authenticated;

create policy user_crypto_private_keys_select_own
  on public.user_crypto_private_keys
  for select
  to authenticated
  using ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_insert_own
  on public.user_crypto_private_keys
  for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_update_own_vault
  on public.user_crypto_private_keys
  for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);


create table public.couple_member_public_keys (
  couple_id uuid not null,
  user_id uuid not null,
  key_version smallint not null default 1 check (key_version = 1),
  curve text not null default 'P-256' check (curve = 'P-256'),
  public_key jsonb not null,
  fingerprint char(64) not null,
  created_at timestamptz not null default now(),

  primary key (couple_id, user_id),
  constraint couple_member_public_keys_member_fk
    foreign key (couple_id, user_id)
    references public.couple_members(couple_id, user_id)
    on delete restrict,

  constraint couple_member_public_keys_jwk_shape check (
    jsonb_typeof(public_key) = 'object'
    and jsonb_object_length(public_key) = 4
    and public_key ?& array['kty', 'crv', 'x', 'y']
    and public_key ->> 'kty' = 'EC'
    and public_key ->> 'crv' = 'P-256'
    and public_key ->> 'x' ~ '^[A-Za-z0-9_-]{43}$'
    and public_key ->> 'y' ~ '^[A-Za-z0-9_-]{43}$'
  ),
  constraint couple_member_public_keys_fingerprint_shape
    check (fingerprint ~ '^[A-F0-9]{64}$')
);

alter table public.couple_member_public_keys enable row level security;

revoke all on table public.couple_member_public_keys from public, anon, authenticated, service_role;
grant select, insert on table public.couple_member_public_keys to authenticated;

create policy couple_member_public_keys_select_active_members
  on public.couple_member_public_keys
  for select
  to authenticated
  using ((select private.is_active_couple_member(couple_id)));

create policy couple_member_public_keys_insert_own_active_membership
  on public.couple_member_public_keys
  for insert
  to authenticated
  with check (
    (select auth.uid()) = user_id
    and (select private.is_active_couple_member(couple_id))
  );

commit;

-- Validação obrigatória antes de aplicar:
-- * testar SELECT/INSERT/UPDATE com dois usuários de teste e um usuário sem vínculo;
-- * confirmar que o participante A não lê o cofre do participante B;
-- * confirmar que ambos leem as duas chaves públicas do próprio casal;
-- * confirmar que usuário externo não lê nem insere chave pública;
-- * confirmar que UPDATE de encrypted_private_key e DELETE são negados;
-- * confirmar que update de vault só afeta a própria linha;
-- * executar Supabase Security Advisors após a migração.

        end
        and case
          when jsonb_typeof(vault -> 'recoveryEnvelope') <> 'object' then false
          else
            jsonb_object_length(vault -> 'recoveryEnvelope') = 7
            and (vault -> 'recoveryEnvelope') ?& array['version', 'algorithm', 'kdf', 'iterations', 'salt', 'iv', 'ciphertext']
            and vault -> 'recoveryEnvelope' ->> 'version' = '1'
            and vault -> 'recoveryEnvelope' ->> 'algorithm' = 'AES-GCM-256'
            and vault -> 'recoveryEnvelope' ->> 'kdf' = 'PBKDF2-SHA256'
            and vault -> 'recoveryEnvelope' ->> 'iterations' = '600000'
            and vault -> 'recoveryEnvelope' ->> 'salt' ~ '^[A-Za-z0-9_-]{22}

  constraint user_crypto_private_keys_envelope_shape check (
    jsonb_typeof(encrypted_private_key) = 'object'
    and jsonb_object_length(encrypted_private_key) = 4
    and encrypted_private_key ?& array['version', 'algorithm', 'iv', 'ciphertext']
    and encrypted_private_key ->> 'version' = '1'
    and encrypted_private_key ->> 'algorithm' = 'AES-GCM-256'
    and encrypted_private_key ->> 'iv' ~ '^[A-Za-z0-9_-]{16}$'
    and encrypted_private_key ->> 'ciphertext' ~ '^[A-Za-z0-9_-]{22,}$'
  )
);

alter table public.user_crypto_private_keys enable row level security;

revoke all on table public.user_crypto_private_keys from public, anon, authenticated, service_role;
grant select, insert on table public.user_crypto_private_keys to authenticated;
grant update (vault) on table public.user_crypto_private_keys to authenticated;

create policy user_crypto_private_keys_select_own
  on public.user_crypto_private_keys
  for select
  to authenticated
  using ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_insert_own
  on public.user_crypto_private_keys
  for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_update_own_vault
  on public.user_crypto_private_keys
  for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);


create table public.couple_member_public_keys (
  couple_id uuid not null,
  user_id uuid not null,
  key_version smallint not null default 1 check (key_version = 1),
  curve text not null default 'P-256' check (curve = 'P-256'),
  public_key jsonb not null,
  fingerprint char(64) not null,
  created_at timestamptz not null default now(),

  primary key (couple_id, user_id),
  constraint couple_member_public_keys_member_fk
    foreign key (couple_id, user_id)
    references public.couple_members(couple_id, user_id)
    on delete restrict,

  constraint couple_member_public_keys_jwk_shape check (
    jsonb_typeof(public_key) = 'object'
    and jsonb_object_length(public_key) = 4
    and public_key ?& array['kty', 'crv', 'x', 'y']
    and public_key ->> 'kty' = 'EC'
    and public_key ->> 'crv' = 'P-256'
    and public_key ->> 'x' ~ '^[A-Za-z0-9_-]{43}$'
    and public_key ->> 'y' ~ '^[A-Za-z0-9_-]{43}$'
  ),
  constraint couple_member_public_keys_fingerprint_shape
    check (fingerprint ~ '^[A-F0-9]{64}$')
);

alter table public.couple_member_public_keys enable row level security;

revoke all on table public.couple_member_public_keys from public, anon, authenticated, service_role;
grant select, insert on table public.couple_member_public_keys to authenticated;

create policy couple_member_public_keys_select_active_members
  on public.couple_member_public_keys
  for select
  to authenticated
  using ((select private.is_active_couple_member(couple_id)));

create policy couple_member_public_keys_insert_own_active_membership
  on public.couple_member_public_keys
  for insert
  to authenticated
  with check (
    (select auth.uid()) = user_id
    and (select private.is_active_couple_member(couple_id))
  );

commit;

-- Validação obrigatória antes de aplicar:
-- * testar SELECT/INSERT/UPDATE com dois usuários de teste e um usuário sem vínculo;
-- * confirmar que o participante A não lê o cofre do participante B;
-- * confirmar que ambos leem as duas chaves públicas do próprio casal;
-- * confirmar que usuário externo não lê nem insere chave pública;
-- * confirmar que UPDATE de encrypted_private_key e DELETE são negados;
-- * confirmar que update de vault só afeta a própria linha;
-- * executar Supabase Security Advisors após a migração.

            and vault -> 'recoveryEnvelope' ->> 'iv' ~ '^[A-Za-z0-9_-]{16}

  constraint user_crypto_private_keys_envelope_shape check (
    jsonb_typeof(encrypted_private_key) = 'object'
    and jsonb_object_length(encrypted_private_key) = 4
    and encrypted_private_key ?& array['version', 'algorithm', 'iv', 'ciphertext']
    and encrypted_private_key ->> 'version' = '1'
    and encrypted_private_key ->> 'algorithm' = 'AES-GCM-256'
    and encrypted_private_key ->> 'iv' ~ '^[A-Za-z0-9_-]{16}$'
    and encrypted_private_key ->> 'ciphertext' ~ '^[A-Za-z0-9_-]{22,}$'
  )
);

alter table public.user_crypto_private_keys enable row level security;

revoke all on table public.user_crypto_private_keys from public, anon, authenticated, service_role;
grant select, insert on table public.user_crypto_private_keys to authenticated;
grant update (vault) on table public.user_crypto_private_keys to authenticated;

create policy user_crypto_private_keys_select_own
  on public.user_crypto_private_keys
  for select
  to authenticated
  using ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_insert_own
  on public.user_crypto_private_keys
  for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_update_own_vault
  on public.user_crypto_private_keys
  for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);


create table public.couple_member_public_keys (
  couple_id uuid not null,
  user_id uuid not null,
  key_version smallint not null default 1 check (key_version = 1),
  curve text not null default 'P-256' check (curve = 'P-256'),
  public_key jsonb not null,
  fingerprint char(64) not null,
  created_at timestamptz not null default now(),

  primary key (couple_id, user_id),
  constraint couple_member_public_keys_member_fk
    foreign key (couple_id, user_id)
    references public.couple_members(couple_id, user_id)
    on delete restrict,

  constraint couple_member_public_keys_jwk_shape check (
    jsonb_typeof(public_key) = 'object'
    and jsonb_object_length(public_key) = 4
    and public_key ?& array['kty', 'crv', 'x', 'y']
    and public_key ->> 'kty' = 'EC'
    and public_key ->> 'crv' = 'P-256'
    and public_key ->> 'x' ~ '^[A-Za-z0-9_-]{43}$'
    and public_key ->> 'y' ~ '^[A-Za-z0-9_-]{43}$'
  ),
  constraint couple_member_public_keys_fingerprint_shape
    check (fingerprint ~ '^[A-F0-9]{64}$')
);

alter table public.couple_member_public_keys enable row level security;

revoke all on table public.couple_member_public_keys from public, anon, authenticated, service_role;
grant select, insert on table public.couple_member_public_keys to authenticated;

create policy couple_member_public_keys_select_active_members
  on public.couple_member_public_keys
  for select
  to authenticated
  using ((select private.is_active_couple_member(couple_id)));

create policy couple_member_public_keys_insert_own_active_membership
  on public.couple_member_public_keys
  for insert
  to authenticated
  with check (
    (select auth.uid()) = user_id
    and (select private.is_active_couple_member(couple_id))
  );

commit;

-- Validação obrigatória antes de aplicar:
-- * testar SELECT/INSERT/UPDATE com dois usuários de teste e um usuário sem vínculo;
-- * confirmar que o participante A não lê o cofre do participante B;
-- * confirmar que ambos leem as duas chaves públicas do próprio casal;
-- * confirmar que usuário externo não lê nem insere chave pública;
-- * confirmar que UPDATE de encrypted_private_key e DELETE são negados;
-- * confirmar que update de vault só afeta a própria linha;
-- * executar Supabase Security Advisors após a migração.

            and vault -> 'recoveryEnvelope' ->> 'ciphertext' ~ '^[A-Za-z0-9_-]{64}

  constraint user_crypto_private_keys_envelope_shape check (
    jsonb_typeof(encrypted_private_key) = 'object'
    and jsonb_object_length(encrypted_private_key) = 4
    and encrypted_private_key ?& array['version', 'algorithm', 'iv', 'ciphertext']
    and encrypted_private_key ->> 'version' = '1'
    and encrypted_private_key ->> 'algorithm' = 'AES-GCM-256'
    and encrypted_private_key ->> 'iv' ~ '^[A-Za-z0-9_-]{16}$'
    and encrypted_private_key ->> 'ciphertext' ~ '^[A-Za-z0-9_-]{22,}$'
  )
);

alter table public.user_crypto_private_keys enable row level security;

revoke all on table public.user_crypto_private_keys from public, anon, authenticated, service_role;
grant select, insert on table public.user_crypto_private_keys to authenticated;
grant update (vault) on table public.user_crypto_private_keys to authenticated;

create policy user_crypto_private_keys_select_own
  on public.user_crypto_private_keys
  for select
  to authenticated
  using ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_insert_own
  on public.user_crypto_private_keys
  for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_update_own_vault
  on public.user_crypto_private_keys
  for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);


create table public.couple_member_public_keys (
  couple_id uuid not null,
  user_id uuid not null,
  key_version smallint not null default 1 check (key_version = 1),
  curve text not null default 'P-256' check (curve = 'P-256'),
  public_key jsonb not null,
  fingerprint char(64) not null,
  created_at timestamptz not null default now(),

  primary key (couple_id, user_id),
  constraint couple_member_public_keys_member_fk
    foreign key (couple_id, user_id)
    references public.couple_members(couple_id, user_id)
    on delete restrict,

  constraint couple_member_public_keys_jwk_shape check (
    jsonb_typeof(public_key) = 'object'
    and jsonb_object_length(public_key) = 4
    and public_key ?& array['kty', 'crv', 'x', 'y']
    and public_key ->> 'kty' = 'EC'
    and public_key ->> 'crv' = 'P-256'
    and public_key ->> 'x' ~ '^[A-Za-z0-9_-]{43}$'
    and public_key ->> 'y' ~ '^[A-Za-z0-9_-]{43}$'
  ),
  constraint couple_member_public_keys_fingerprint_shape
    check (fingerprint ~ '^[A-F0-9]{64}$')
);

alter table public.couple_member_public_keys enable row level security;

revoke all on table public.couple_member_public_keys from public, anon, authenticated, service_role;
grant select, insert on table public.couple_member_public_keys to authenticated;

create policy couple_member_public_keys_select_active_members
  on public.couple_member_public_keys
  for select
  to authenticated
  using ((select private.is_active_couple_member(couple_id)));

create policy couple_member_public_keys_insert_own_active_membership
  on public.couple_member_public_keys
  for insert
  to authenticated
  with check (
    (select auth.uid()) = user_id
    and (select private.is_active_couple_member(couple_id))
  );

commit;

-- Validação obrigatória antes de aplicar:
-- * testar SELECT/INSERT/UPDATE com dois usuários de teste e um usuário sem vínculo;
-- * confirmar que o participante A não lê o cofre do participante B;
-- * confirmar que ambos leem as duas chaves públicas do próprio casal;
-- * confirmar que usuário externo não lê nem insere chave pública;
-- * confirmar que UPDATE de encrypted_private_key e DELETE são negados;
-- * confirmar que update de vault só afeta a própria linha;
-- * executar Supabase Security Advisors após a migração.

        end
    end
  ),

  constraint user_crypto_private_keys_envelope_shape check (
    jsonb_typeof(encrypted_private_key) = 'object'
    and jsonb_object_length(encrypted_private_key) = 4
    and encrypted_private_key ?& array['version', 'algorithm', 'iv', 'ciphertext']
    and encrypted_private_key ->> 'version' = '1'
    and encrypted_private_key ->> 'algorithm' = 'AES-GCM-256'
    and encrypted_private_key ->> 'iv' ~ '^[A-Za-z0-9_-]{16}$'
    and encrypted_private_key ->> 'ciphertext' ~ '^[A-Za-z0-9_-]{22,}$'
  )
);

alter table public.user_crypto_private_keys enable row level security;

revoke all on table public.user_crypto_private_keys from public, anon, authenticated, service_role;
grant select, insert on table public.user_crypto_private_keys to authenticated;
grant update (vault) on table public.user_crypto_private_keys to authenticated;

create policy user_crypto_private_keys_select_own
  on public.user_crypto_private_keys
  for select
  to authenticated
  using ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_insert_own
  on public.user_crypto_private_keys
  for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_update_own_vault
  on public.user_crypto_private_keys
  for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);


create table public.couple_member_public_keys (
  couple_id uuid not null,
  user_id uuid not null,
  key_version smallint not null default 1 check (key_version = 1),
  curve text not null default 'P-256' check (curve = 'P-256'),
  public_key jsonb not null,
  fingerprint char(64) not null,
  created_at timestamptz not null default now(),

  primary key (couple_id, user_id),
  constraint couple_member_public_keys_member_fk
    foreign key (couple_id, user_id)
    references public.couple_members(couple_id, user_id)
    on delete restrict,

  constraint couple_member_public_keys_jwk_shape check (
    jsonb_typeof(public_key) = 'object'
    and jsonb_object_length(public_key) = 4
    and public_key ?& array['kty', 'crv', 'x', 'y']
    and public_key ->> 'kty' = 'EC'
    and public_key ->> 'crv' = 'P-256'
    and public_key ->> 'x' ~ '^[A-Za-z0-9_-]{43}$'
    and public_key ->> 'y' ~ '^[A-Za-z0-9_-]{43}$'
  ),
  constraint couple_member_public_keys_fingerprint_shape
    check (fingerprint ~ '^[A-F0-9]{64}$')
);

alter table public.couple_member_public_keys enable row level security;

revoke all on table public.couple_member_public_keys from public, anon, authenticated, service_role;
grant select, insert on table public.couple_member_public_keys to authenticated;

create policy couple_member_public_keys_select_active_members
  on public.couple_member_public_keys
  for select
  to authenticated
  using ((select private.is_active_couple_member(couple_id)));

create policy couple_member_public_keys_insert_own_active_membership
  on public.couple_member_public_keys
  for insert
  to authenticated
  with check (
    (select auth.uid()) = user_id
    and (select private.is_active_couple_member(couple_id))
  );

commit;

-- Validação obrigatória antes de aplicar:
-- * testar SELECT/INSERT/UPDATE com dois usuários de teste e um usuário sem vínculo;
-- * confirmar que o participante A não lê o cofre do participante B;
-- * confirmar que ambos leem as duas chaves públicas do próprio casal;
-- * confirmar que usuário externo não lê nem insere chave pública;
-- * confirmar que UPDATE de encrypted_private_key e DELETE são negados;
-- * confirmar que update de vault só afeta a própria linha;
-- * executar Supabase Security Advisors após a migração.

        and public_key ->> 'y' ~ '^[A-Za-z0-9_-]{43}
  constraint couple_member_public_keys_fingerprint_shape
    check (fingerprint ~ '^[A-F0-9]{64}$')
);

alter table public.couple_member_public_keys enable row level security;

revoke all on table public.couple_member_public_keys from public, anon, authenticated, service_role;
grant select, insert on table public.couple_member_public_keys to authenticated;

create policy couple_member_public_keys_select_active_members
  on public.couple_member_public_keys
  for select
  to authenticated
  using ((select private.is_active_couple_member(couple_id)));

create policy couple_member_public_keys_insert_own_active_membership
  on public.couple_member_public_keys
  for insert
  to authenticated
  with check (
    (select auth.uid()) = user_id
    and (select private.is_active_couple_member(couple_id))
  );

commit;

-- Validação obrigatória antes de aplicar:
-- * testar SELECT/INSERT/UPDATE com dois usuários de teste e um usuário sem vínculo;
-- * confirmar que o participante A não lê o cofre do participante B;
-- * confirmar que ambos leem as duas chaves públicas do próprio casal;
-- * confirmar que usuário externo não lê nem insere chave pública;
-- * confirmar que UPDATE de encrypted_private_key e DELETE são negados;
-- * confirmar que update de vault só afeta a própria linha;
-- * executar Supabase Security Advisors após a migração.

            and vault -> 'passwordEnvelope' ->> 'iv' ~ '^[A-Za-z0-9_-]{16}

  constraint user_crypto_private_keys_envelope_shape check (
    jsonb_typeof(encrypted_private_key) = 'object'
    and jsonb_object_length(encrypted_private_key) = 4
    and encrypted_private_key ?& array['version', 'algorithm', 'iv', 'ciphertext']
    and encrypted_private_key ->> 'version' = '1'
    and encrypted_private_key ->> 'algorithm' = 'AES-GCM-256'
    and encrypted_private_key ->> 'iv' ~ '^[A-Za-z0-9_-]{16}$'
    and encrypted_private_key ->> 'ciphertext' ~ '^[A-Za-z0-9_-]{22,}$'
  )
);

alter table public.user_crypto_private_keys enable row level security;

revoke all on table public.user_crypto_private_keys from public, anon, authenticated, service_role;
grant select, insert on table public.user_crypto_private_keys to authenticated;
grant update (vault) on table public.user_crypto_private_keys to authenticated;

create policy user_crypto_private_keys_select_own
  on public.user_crypto_private_keys
  for select
  to authenticated
  using ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_insert_own
  on public.user_crypto_private_keys
  for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_update_own_vault
  on public.user_crypto_private_keys
  for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);


create table public.couple_member_public_keys (
  couple_id uuid not null,
  user_id uuid not null,
  key_version smallint not null default 1 check (key_version = 1),
  curve text not null default 'P-256' check (curve = 'P-256'),
  public_key jsonb not null,
  fingerprint char(64) not null,
  created_at timestamptz not null default now(),

  primary key (couple_id, user_id),
  constraint couple_member_public_keys_member_fk
    foreign key (couple_id, user_id)
    references public.couple_members(couple_id, user_id)
    on delete restrict,

  constraint couple_member_public_keys_jwk_shape check (
    jsonb_typeof(public_key) = 'object'
    and jsonb_object_length(public_key) = 4
    and public_key ?& array['kty', 'crv', 'x', 'y']
    and public_key ->> 'kty' = 'EC'
    and public_key ->> 'crv' = 'P-256'
    and public_key ->> 'x' ~ '^[A-Za-z0-9_-]{43}$'
    and public_key ->> 'y' ~ '^[A-Za-z0-9_-]{43}$'
  ),
  constraint couple_member_public_keys_fingerprint_shape
    check (fingerprint ~ '^[A-F0-9]{64}$')
);

alter table public.couple_member_public_keys enable row level security;

revoke all on table public.couple_member_public_keys from public, anon, authenticated, service_role;
grant select, insert on table public.couple_member_public_keys to authenticated;

create policy couple_member_public_keys_select_active_members
  on public.couple_member_public_keys
  for select
  to authenticated
  using ((select private.is_active_couple_member(couple_id)));

create policy couple_member_public_keys_insert_own_active_membership
  on public.couple_member_public_keys
  for insert
  to authenticated
  with check (
    (select auth.uid()) = user_id
    and (select private.is_active_couple_member(couple_id))
  );

commit;

-- Validação obrigatória antes de aplicar:
-- * testar SELECT/INSERT/UPDATE com dois usuários de teste e um usuário sem vínculo;
-- * confirmar que o participante A não lê o cofre do participante B;
-- * confirmar que ambos leem as duas chaves públicas do próprio casal;
-- * confirmar que usuário externo não lê nem insere chave pública;
-- * confirmar que UPDATE de encrypted_private_key e DELETE são negados;
-- * confirmar que update de vault só afeta a própria linha;
-- * executar Supabase Security Advisors após a migração.

            and vault -> 'passwordEnvelope' ->> 'ciphertext' ~ '^[A-Za-z0-9_-]{64}

  constraint user_crypto_private_keys_envelope_shape check (
    jsonb_typeof(encrypted_private_key) = 'object'
    and jsonb_object_length(encrypted_private_key) = 4
    and encrypted_private_key ?& array['version', 'algorithm', 'iv', 'ciphertext']
    and encrypted_private_key ->> 'version' = '1'
    and encrypted_private_key ->> 'algorithm' = 'AES-GCM-256'
    and encrypted_private_key ->> 'iv' ~ '^[A-Za-z0-9_-]{16}$'
    and encrypted_private_key ->> 'ciphertext' ~ '^[A-Za-z0-9_-]{22,}$'
  )
);

alter table public.user_crypto_private_keys enable row level security;

revoke all on table public.user_crypto_private_keys from public, anon, authenticated, service_role;
grant select, insert on table public.user_crypto_private_keys to authenticated;
grant update (vault) on table public.user_crypto_private_keys to authenticated;

create policy user_crypto_private_keys_select_own
  on public.user_crypto_private_keys
  for select
  to authenticated
  using ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_insert_own
  on public.user_crypto_private_keys
  for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_update_own_vault
  on public.user_crypto_private_keys
  for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);


create table public.couple_member_public_keys (
  couple_id uuid not null,
  user_id uuid not null,
  key_version smallint not null default 1 check (key_version = 1),
  curve text not null default 'P-256' check (curve = 'P-256'),
  public_key jsonb not null,
  fingerprint char(64) not null,
  created_at timestamptz not null default now(),

  primary key (couple_id, user_id),
  constraint couple_member_public_keys_member_fk
    foreign key (couple_id, user_id)
    references public.couple_members(couple_id, user_id)
    on delete restrict,

  constraint couple_member_public_keys_jwk_shape check (
    jsonb_typeof(public_key) = 'object'
    and jsonb_object_length(public_key) = 4
    and public_key ?& array['kty', 'crv', 'x', 'y']
    and public_key ->> 'kty' = 'EC'
    and public_key ->> 'crv' = 'P-256'
    and public_key ->> 'x' ~ '^[A-Za-z0-9_-]{43}$'
    and public_key ->> 'y' ~ '^[A-Za-z0-9_-]{43}$'
  ),
  constraint couple_member_public_keys_fingerprint_shape
    check (fingerprint ~ '^[A-F0-9]{64}$')
);

alter table public.couple_member_public_keys enable row level security;

revoke all on table public.couple_member_public_keys from public, anon, authenticated, service_role;
grant select, insert on table public.couple_member_public_keys to authenticated;

create policy couple_member_public_keys_select_active_members
  on public.couple_member_public_keys
  for select
  to authenticated
  using ((select private.is_active_couple_member(couple_id)));

create policy couple_member_public_keys_insert_own_active_membership
  on public.couple_member_public_keys
  for insert
  to authenticated
  with check (
    (select auth.uid()) = user_id
    and (select private.is_active_couple_member(couple_id))
  );

commit;

-- Validação obrigatória antes de aplicar:
-- * testar SELECT/INSERT/UPDATE com dois usuários de teste e um usuário sem vínculo;
-- * confirmar que o participante A não lê o cofre do participante B;
-- * confirmar que ambos leem as duas chaves públicas do próprio casal;
-- * confirmar que usuário externo não lê nem insere chave pública;
-- * confirmar que UPDATE de encrypted_private_key e DELETE são negados;
-- * confirmar que update de vault só afeta a própria linha;
-- * executar Supabase Security Advisors após a migração.

        end
        and case
          when jsonb_typeof(vault -> 'recoveryEnvelope') <> 'object' then false
          else
            jsonb_object_length(vault -> 'recoveryEnvelope') = 7
            and (vault -> 'recoveryEnvelope') ?& array['version', 'algorithm', 'kdf', 'iterations', 'salt', 'iv', 'ciphertext']
            and vault -> 'recoveryEnvelope' ->> 'version' = '1'
            and vault -> 'recoveryEnvelope' ->> 'algorithm' = 'AES-GCM-256'
            and vault -> 'recoveryEnvelope' ->> 'kdf' = 'PBKDF2-SHA256'
            and vault -> 'recoveryEnvelope' ->> 'iterations' = '600000'
            and vault -> 'recoveryEnvelope' ->> 'salt' ~ '^[A-Za-z0-9_-]{22}

  constraint user_crypto_private_keys_envelope_shape check (
    jsonb_typeof(encrypted_private_key) = 'object'
    and jsonb_object_length(encrypted_private_key) = 4
    and encrypted_private_key ?& array['version', 'algorithm', 'iv', 'ciphertext']
    and encrypted_private_key ->> 'version' = '1'
    and encrypted_private_key ->> 'algorithm' = 'AES-GCM-256'
    and encrypted_private_key ->> 'iv' ~ '^[A-Za-z0-9_-]{16}$'
    and encrypted_private_key ->> 'ciphertext' ~ '^[A-Za-z0-9_-]{22,}$'
  )
);

alter table public.user_crypto_private_keys enable row level security;

revoke all on table public.user_crypto_private_keys from public, anon, authenticated, service_role;
grant select, insert on table public.user_crypto_private_keys to authenticated;
grant update (vault) on table public.user_crypto_private_keys to authenticated;

create policy user_crypto_private_keys_select_own
  on public.user_crypto_private_keys
  for select
  to authenticated
  using ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_insert_own
  on public.user_crypto_private_keys
  for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_update_own_vault
  on public.user_crypto_private_keys
  for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);


create table public.couple_member_public_keys (
  couple_id uuid not null,
  user_id uuid not null,
  key_version smallint not null default 1 check (key_version = 1),
  curve text not null default 'P-256' check (curve = 'P-256'),
  public_key jsonb not null,
  fingerprint char(64) not null,
  created_at timestamptz not null default now(),

  primary key (couple_id, user_id),
  constraint couple_member_public_keys_member_fk
    foreign key (couple_id, user_id)
    references public.couple_members(couple_id, user_id)
    on delete restrict,

  constraint couple_member_public_keys_jwk_shape check (
    jsonb_typeof(public_key) = 'object'
    and jsonb_object_length(public_key) = 4
    and public_key ?& array['kty', 'crv', 'x', 'y']
    and public_key ->> 'kty' = 'EC'
    and public_key ->> 'crv' = 'P-256'
    and public_key ->> 'x' ~ '^[A-Za-z0-9_-]{43}$'
    and public_key ->> 'y' ~ '^[A-Za-z0-9_-]{43}$'
  ),
  constraint couple_member_public_keys_fingerprint_shape
    check (fingerprint ~ '^[A-F0-9]{64}$')
);

alter table public.couple_member_public_keys enable row level security;

revoke all on table public.couple_member_public_keys from public, anon, authenticated, service_role;
grant select, insert on table public.couple_member_public_keys to authenticated;

create policy couple_member_public_keys_select_active_members
  on public.couple_member_public_keys
  for select
  to authenticated
  using ((select private.is_active_couple_member(couple_id)));

create policy couple_member_public_keys_insert_own_active_membership
  on public.couple_member_public_keys
  for insert
  to authenticated
  with check (
    (select auth.uid()) = user_id
    and (select private.is_active_couple_member(couple_id))
  );

commit;

-- Validação obrigatória antes de aplicar:
-- * testar SELECT/INSERT/UPDATE com dois usuários de teste e um usuário sem vínculo;
-- * confirmar que o participante A não lê o cofre do participante B;
-- * confirmar que ambos leem as duas chaves públicas do próprio casal;
-- * confirmar que usuário externo não lê nem insere chave pública;
-- * confirmar que UPDATE de encrypted_private_key e DELETE são negados;
-- * confirmar que update de vault só afeta a própria linha;
-- * executar Supabase Security Advisors após a migração.

            and vault -> 'recoveryEnvelope' ->> 'iv' ~ '^[A-Za-z0-9_-]{16}

  constraint user_crypto_private_keys_envelope_shape check (
    jsonb_typeof(encrypted_private_key) = 'object'
    and jsonb_object_length(encrypted_private_key) = 4
    and encrypted_private_key ?& array['version', 'algorithm', 'iv', 'ciphertext']
    and encrypted_private_key ->> 'version' = '1'
    and encrypted_private_key ->> 'algorithm' = 'AES-GCM-256'
    and encrypted_private_key ->> 'iv' ~ '^[A-Za-z0-9_-]{16}$'
    and encrypted_private_key ->> 'ciphertext' ~ '^[A-Za-z0-9_-]{22,}$'
  )
);

alter table public.user_crypto_private_keys enable row level security;

revoke all on table public.user_crypto_private_keys from public, anon, authenticated, service_role;
grant select, insert on table public.user_crypto_private_keys to authenticated;
grant update (vault) on table public.user_crypto_private_keys to authenticated;

create policy user_crypto_private_keys_select_own
  on public.user_crypto_private_keys
  for select
  to authenticated
  using ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_insert_own
  on public.user_crypto_private_keys
  for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_update_own_vault
  on public.user_crypto_private_keys
  for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);


create table public.couple_member_public_keys (
  couple_id uuid not null,
  user_id uuid not null,
  key_version smallint not null default 1 check (key_version = 1),
  curve text not null default 'P-256' check (curve = 'P-256'),
  public_key jsonb not null,
  fingerprint char(64) not null,
  created_at timestamptz not null default now(),

  primary key (couple_id, user_id),
  constraint couple_member_public_keys_member_fk
    foreign key (couple_id, user_id)
    references public.couple_members(couple_id, user_id)
    on delete restrict,

  constraint couple_member_public_keys_jwk_shape check (
    jsonb_typeof(public_key) = 'object'
    and jsonb_object_length(public_key) = 4
    and public_key ?& array['kty', 'crv', 'x', 'y']
    and public_key ->> 'kty' = 'EC'
    and public_key ->> 'crv' = 'P-256'
    and public_key ->> 'x' ~ '^[A-Za-z0-9_-]{43}$'
    and public_key ->> 'y' ~ '^[A-Za-z0-9_-]{43}$'
  ),
  constraint couple_member_public_keys_fingerprint_shape
    check (fingerprint ~ '^[A-F0-9]{64}$')
);

alter table public.couple_member_public_keys enable row level security;

revoke all on table public.couple_member_public_keys from public, anon, authenticated, service_role;
grant select, insert on table public.couple_member_public_keys to authenticated;

create policy couple_member_public_keys_select_active_members
  on public.couple_member_public_keys
  for select
  to authenticated
  using ((select private.is_active_couple_member(couple_id)));

create policy couple_member_public_keys_insert_own_active_membership
  on public.couple_member_public_keys
  for insert
  to authenticated
  with check (
    (select auth.uid()) = user_id
    and (select private.is_active_couple_member(couple_id))
  );

commit;

-- Validação obrigatória antes de aplicar:
-- * testar SELECT/INSERT/UPDATE com dois usuários de teste e um usuário sem vínculo;
-- * confirmar que o participante A não lê o cofre do participante B;
-- * confirmar que ambos leem as duas chaves públicas do próprio casal;
-- * confirmar que usuário externo não lê nem insere chave pública;
-- * confirmar que UPDATE de encrypted_private_key e DELETE são negados;
-- * confirmar que update de vault só afeta a própria linha;
-- * executar Supabase Security Advisors após a migração.

            and vault -> 'recoveryEnvelope' ->> 'ciphertext' ~ '^[A-Za-z0-9_-]{64}

  constraint user_crypto_private_keys_envelope_shape check (
    jsonb_typeof(encrypted_private_key) = 'object'
    and jsonb_object_length(encrypted_private_key) = 4
    and encrypted_private_key ?& array['version', 'algorithm', 'iv', 'ciphertext']
    and encrypted_private_key ->> 'version' = '1'
    and encrypted_private_key ->> 'algorithm' = 'AES-GCM-256'
    and encrypted_private_key ->> 'iv' ~ '^[A-Za-z0-9_-]{16}$'
    and encrypted_private_key ->> 'ciphertext' ~ '^[A-Za-z0-9_-]{22,}$'
  )
);

alter table public.user_crypto_private_keys enable row level security;

revoke all on table public.user_crypto_private_keys from public, anon, authenticated, service_role;
grant select, insert on table public.user_crypto_private_keys to authenticated;
grant update (vault) on table public.user_crypto_private_keys to authenticated;

create policy user_crypto_private_keys_select_own
  on public.user_crypto_private_keys
  for select
  to authenticated
  using ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_insert_own
  on public.user_crypto_private_keys
  for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_update_own_vault
  on public.user_crypto_private_keys
  for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);


create table public.couple_member_public_keys (
  couple_id uuid not null,
  user_id uuid not null,
  key_version smallint not null default 1 check (key_version = 1),
  curve text not null default 'P-256' check (curve = 'P-256'),
  public_key jsonb not null,
  fingerprint char(64) not null,
  created_at timestamptz not null default now(),

  primary key (couple_id, user_id),
  constraint couple_member_public_keys_member_fk
    foreign key (couple_id, user_id)
    references public.couple_members(couple_id, user_id)
    on delete restrict,

  constraint couple_member_public_keys_jwk_shape check (
    jsonb_typeof(public_key) = 'object'
    and jsonb_object_length(public_key) = 4
    and public_key ?& array['kty', 'crv', 'x', 'y']
    and public_key ->> 'kty' = 'EC'
    and public_key ->> 'crv' = 'P-256'
    and public_key ->> 'x' ~ '^[A-Za-z0-9_-]{43}$'
    and public_key ->> 'y' ~ '^[A-Za-z0-9_-]{43}$'
  ),
  constraint couple_member_public_keys_fingerprint_shape
    check (fingerprint ~ '^[A-F0-9]{64}$')
);

alter table public.couple_member_public_keys enable row level security;

revoke all on table public.couple_member_public_keys from public, anon, authenticated, service_role;
grant select, insert on table public.couple_member_public_keys to authenticated;

create policy couple_member_public_keys_select_active_members
  on public.couple_member_public_keys
  for select
  to authenticated
  using ((select private.is_active_couple_member(couple_id)));

create policy couple_member_public_keys_insert_own_active_membership
  on public.couple_member_public_keys
  for insert
  to authenticated
  with check (
    (select auth.uid()) = user_id
    and (select private.is_active_couple_member(couple_id))
  );

commit;

-- Validação obrigatória antes de aplicar:
-- * testar SELECT/INSERT/UPDATE com dois usuários de teste e um usuário sem vínculo;
-- * confirmar que o participante A não lê o cofre do participante B;
-- * confirmar que ambos leem as duas chaves públicas do próprio casal;
-- * confirmar que usuário externo não lê nem insere chave pública;
-- * confirmar que UPDATE de encrypted_private_key e DELETE são negados;
-- * confirmar que update de vault só afeta a própria linha;
-- * executar Supabase Security Advisors após a migração.

        end
    end
  ),

  constraint user_crypto_private_keys_envelope_shape check (
    jsonb_typeof(encrypted_private_key) = 'object'
    and jsonb_object_length(encrypted_private_key) = 4
    and encrypted_private_key ?& array['version', 'algorithm', 'iv', 'ciphertext']
    and encrypted_private_key ->> 'version' = '1'
    and encrypted_private_key ->> 'algorithm' = 'AES-GCM-256'
    and encrypted_private_key ->> 'iv' ~ '^[A-Za-z0-9_-]{16}$'
    and encrypted_private_key ->> 'ciphertext' ~ '^[A-Za-z0-9_-]{22,}$'
  )
);

alter table public.user_crypto_private_keys enable row level security;

revoke all on table public.user_crypto_private_keys from public, anon, authenticated, service_role;
grant select, insert on table public.user_crypto_private_keys to authenticated;
grant update (vault) on table public.user_crypto_private_keys to authenticated;

create policy user_crypto_private_keys_select_own
  on public.user_crypto_private_keys
  for select
  to authenticated
  using ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_insert_own
  on public.user_crypto_private_keys
  for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_update_own_vault
  on public.user_crypto_private_keys
  for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);


create table public.couple_member_public_keys (
  couple_id uuid not null,
  user_id uuid not null,
  key_version smallint not null default 1 check (key_version = 1),
  curve text not null default 'P-256' check (curve = 'P-256'),
  public_key jsonb not null,
  fingerprint char(64) not null,
  created_at timestamptz not null default now(),

  primary key (couple_id, user_id),
  constraint couple_member_public_keys_member_fk
    foreign key (couple_id, user_id)
    references public.couple_members(couple_id, user_id)
    on delete restrict,

  constraint couple_member_public_keys_jwk_shape check (
    jsonb_typeof(public_key) = 'object'
    and jsonb_object_length(public_key) = 4
    and public_key ?& array['kty', 'crv', 'x', 'y']
    and public_key ->> 'kty' = 'EC'
    and public_key ->> 'crv' = 'P-256'
    and public_key ->> 'x' ~ '^[A-Za-z0-9_-]{43}$'
    and public_key ->> 'y' ~ '^[A-Za-z0-9_-]{43}$'
  ),
  constraint couple_member_public_keys_fingerprint_shape
    check (fingerprint ~ '^[A-F0-9]{64}$')
);

alter table public.couple_member_public_keys enable row level security;

revoke all on table public.couple_member_public_keys from public, anon, authenticated, service_role;
grant select, insert on table public.couple_member_public_keys to authenticated;

create policy couple_member_public_keys_select_active_members
  on public.couple_member_public_keys
  for select
  to authenticated
  using ((select private.is_active_couple_member(couple_id)));

create policy couple_member_public_keys_insert_own_active_membership
  on public.couple_member_public_keys
  for insert
  to authenticated
  with check (
    (select auth.uid()) = user_id
    and (select private.is_active_couple_member(couple_id))
  );

commit;

-- Validação obrigatória antes de aplicar:
-- * testar SELECT/INSERT/UPDATE com dois usuários de teste e um usuário sem vínculo;
-- * confirmar que o participante A não lê o cofre do participante B;
-- * confirmar que ambos leem as duas chaves públicas do próprio casal;
-- * confirmar que usuário externo não lê nem insere chave pública;
-- * confirmar que UPDATE de encrypted_private_key e DELETE são negados;
-- * confirmar que update de vault só afeta a própria linha;
-- * executar Supabase Security Advisors após a migração.

        and encrypted_private_key ->> 'ciphertext' ~ '^[A-Za-z0-9_-]{22,}
);

alter table public.user_crypto_private_keys enable row level security;

revoke all on table public.user_crypto_private_keys from public, anon, authenticated, service_role;
grant select, insert on table public.user_crypto_private_keys to authenticated;
grant update (vault) on table public.user_crypto_private_keys to authenticated;

create policy user_crypto_private_keys_select_own
  on public.user_crypto_private_keys
  for select
  to authenticated
  using ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_insert_own
  on public.user_crypto_private_keys
  for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_update_own_vault
  on public.user_crypto_private_keys
  for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);


create table public.couple_member_public_keys (
  couple_id uuid not null,
  user_id uuid not null,
  key_version smallint not null default 1 check (key_version = 1),
  curve text not null default 'P-256' check (curve = 'P-256'),
  public_key jsonb not null,
  fingerprint char(64) not null,
  created_at timestamptz not null default now(),

  primary key (couple_id, user_id),
  constraint couple_member_public_keys_member_fk
    foreign key (couple_id, user_id)
    references public.couple_members(couple_id, user_id)
    on delete restrict,

  constraint couple_member_public_keys_jwk_shape check (
    jsonb_typeof(public_key) = 'object'
    and jsonb_object_length(public_key) = 4
    and public_key ?& array['kty', 'crv', 'x', 'y']
    and public_key ->> 'kty' = 'EC'
    and public_key ->> 'crv' = 'P-256'
    and public_key ->> 'x' ~ '^[A-Za-z0-9_-]{43}$'
    and public_key ->> 'y' ~ '^[A-Za-z0-9_-]{43}$'
  ),
  constraint couple_member_public_keys_fingerprint_shape
    check (fingerprint ~ '^[A-F0-9]{64}$')
);

alter table public.couple_member_public_keys enable row level security;

revoke all on table public.couple_member_public_keys from public, anon, authenticated, service_role;
grant select, insert on table public.couple_member_public_keys to authenticated;

create policy couple_member_public_keys_select_active_members
  on public.couple_member_public_keys
  for select
  to authenticated
  using ((select private.is_active_couple_member(couple_id)));

create policy couple_member_public_keys_insert_own_active_membership
  on public.couple_member_public_keys
  for insert
  to authenticated
  with check (
    (select auth.uid()) = user_id
    and (select private.is_active_couple_member(couple_id))
  );

commit;

-- Validação obrigatória antes de aplicar:
-- * testar SELECT/INSERT/UPDATE com dois usuários de teste e um usuário sem vínculo;
-- * confirmar que o participante A não lê o cofre do participante B;
-- * confirmar que ambos leem as duas chaves públicas do próprio casal;
-- * confirmar que usuário externo não lê nem insere chave pública;
-- * confirmar que UPDATE de encrypted_private_key e DELETE são negados;
-- * confirmar que update de vault só afeta a própria linha;
-- * executar Supabase Security Advisors após a migração.

            and vault -> 'passwordEnvelope' ->> 'iv' ~ '^[A-Za-z0-9_-]{16}

  constraint user_crypto_private_keys_envelope_shape check (
    jsonb_typeof(encrypted_private_key) = 'object'
    and jsonb_object_length(encrypted_private_key) = 4
    and encrypted_private_key ?& array['version', 'algorithm', 'iv', 'ciphertext']
    and encrypted_private_key ->> 'version' = '1'
    and encrypted_private_key ->> 'algorithm' = 'AES-GCM-256'
    and encrypted_private_key ->> 'iv' ~ '^[A-Za-z0-9_-]{16}$'
    and encrypted_private_key ->> 'ciphertext' ~ '^[A-Za-z0-9_-]{22,}$'
  )
);

alter table public.user_crypto_private_keys enable row level security;

revoke all on table public.user_crypto_private_keys from public, anon, authenticated, service_role;
grant select, insert on table public.user_crypto_private_keys to authenticated;
grant update (vault) on table public.user_crypto_private_keys to authenticated;

create policy user_crypto_private_keys_select_own
  on public.user_crypto_private_keys
  for select
  to authenticated
  using ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_insert_own
  on public.user_crypto_private_keys
  for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_update_own_vault
  on public.user_crypto_private_keys
  for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);


create table public.couple_member_public_keys (
  couple_id uuid not null,
  user_id uuid not null,
  key_version smallint not null default 1 check (key_version = 1),
  curve text not null default 'P-256' check (curve = 'P-256'),
  public_key jsonb not null,
  fingerprint char(64) not null,
  created_at timestamptz not null default now(),

  primary key (couple_id, user_id),
  constraint couple_member_public_keys_member_fk
    foreign key (couple_id, user_id)
    references public.couple_members(couple_id, user_id)
    on delete restrict,

  constraint couple_member_public_keys_jwk_shape check (
    jsonb_typeof(public_key) = 'object'
    and jsonb_object_length(public_key) = 4
    and public_key ?& array['kty', 'crv', 'x', 'y']
    and public_key ->> 'kty' = 'EC'
    and public_key ->> 'crv' = 'P-256'
    and public_key ->> 'x' ~ '^[A-Za-z0-9_-]{43}$'
    and public_key ->> 'y' ~ '^[A-Za-z0-9_-]{43}$'
  ),
  constraint couple_member_public_keys_fingerprint_shape
    check (fingerprint ~ '^[A-F0-9]{64}$')
);

alter table public.couple_member_public_keys enable row level security;

revoke all on table public.couple_member_public_keys from public, anon, authenticated, service_role;
grant select, insert on table public.couple_member_public_keys to authenticated;

create policy couple_member_public_keys_select_active_members
  on public.couple_member_public_keys
  for select
  to authenticated
  using ((select private.is_active_couple_member(couple_id)));

create policy couple_member_public_keys_insert_own_active_membership
  on public.couple_member_public_keys
  for insert
  to authenticated
  with check (
    (select auth.uid()) = user_id
    and (select private.is_active_couple_member(couple_id))
  );

commit;

-- Validação obrigatória antes de aplicar:
-- * testar SELECT/INSERT/UPDATE com dois usuários de teste e um usuário sem vínculo;
-- * confirmar que o participante A não lê o cofre do participante B;
-- * confirmar que ambos leem as duas chaves públicas do próprio casal;
-- * confirmar que usuário externo não lê nem insere chave pública;
-- * confirmar que UPDATE de encrypted_private_key e DELETE são negados;
-- * confirmar que update de vault só afeta a própria linha;
-- * executar Supabase Security Advisors após a migração.

            and vault -> 'passwordEnvelope' ->> 'ciphertext' ~ '^[A-Za-z0-9_-]{64}

  constraint user_crypto_private_keys_envelope_shape check (
    jsonb_typeof(encrypted_private_key) = 'object'
    and jsonb_object_length(encrypted_private_key) = 4
    and encrypted_private_key ?& array['version', 'algorithm', 'iv', 'ciphertext']
    and encrypted_private_key ->> 'version' = '1'
    and encrypted_private_key ->> 'algorithm' = 'AES-GCM-256'
    and encrypted_private_key ->> 'iv' ~ '^[A-Za-z0-9_-]{16}$'
    and encrypted_private_key ->> 'ciphertext' ~ '^[A-Za-z0-9_-]{22,}$'
  )
);

alter table public.user_crypto_private_keys enable row level security;

revoke all on table public.user_crypto_private_keys from public, anon, authenticated, service_role;
grant select, insert on table public.user_crypto_private_keys to authenticated;
grant update (vault) on table public.user_crypto_private_keys to authenticated;

create policy user_crypto_private_keys_select_own
  on public.user_crypto_private_keys
  for select
  to authenticated
  using ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_insert_own
  on public.user_crypto_private_keys
  for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_update_own_vault
  on public.user_crypto_private_keys
  for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);


create table public.couple_member_public_keys (
  couple_id uuid not null,
  user_id uuid not null,
  key_version smallint not null default 1 check (key_version = 1),
  curve text not null default 'P-256' check (curve = 'P-256'),
  public_key jsonb not null,
  fingerprint char(64) not null,
  created_at timestamptz not null default now(),

  primary key (couple_id, user_id),
  constraint couple_member_public_keys_member_fk
    foreign key (couple_id, user_id)
    references public.couple_members(couple_id, user_id)
    on delete restrict,

  constraint couple_member_public_keys_jwk_shape check (
    jsonb_typeof(public_key) = 'object'
    and jsonb_object_length(public_key) = 4
    and public_key ?& array['kty', 'crv', 'x', 'y']
    and public_key ->> 'kty' = 'EC'
    and public_key ->> 'crv' = 'P-256'
    and public_key ->> 'x' ~ '^[A-Za-z0-9_-]{43}$'
    and public_key ->> 'y' ~ '^[A-Za-z0-9_-]{43}$'
  ),
  constraint couple_member_public_keys_fingerprint_shape
    check (fingerprint ~ '^[A-F0-9]{64}$')
);

alter table public.couple_member_public_keys enable row level security;

revoke all on table public.couple_member_public_keys from public, anon, authenticated, service_role;
grant select, insert on table public.couple_member_public_keys to authenticated;

create policy couple_member_public_keys_select_active_members
  on public.couple_member_public_keys
  for select
  to authenticated
  using ((select private.is_active_couple_member(couple_id)));

create policy couple_member_public_keys_insert_own_active_membership
  on public.couple_member_public_keys
  for insert
  to authenticated
  with check (
    (select auth.uid()) = user_id
    and (select private.is_active_couple_member(couple_id))
  );

commit;

-- Validação obrigatória antes de aplicar:
-- * testar SELECT/INSERT/UPDATE com dois usuários de teste e um usuário sem vínculo;
-- * confirmar que o participante A não lê o cofre do participante B;
-- * confirmar que ambos leem as duas chaves públicas do próprio casal;
-- * confirmar que usuário externo não lê nem insere chave pública;
-- * confirmar que UPDATE de encrypted_private_key e DELETE são negados;
-- * confirmar que update de vault só afeta a própria linha;
-- * executar Supabase Security Advisors após a migração.

        end
        and case
          when jsonb_typeof(vault -> 'recoveryEnvelope') <> 'object' then false
          else
            jsonb_object_length(vault -> 'recoveryEnvelope') = 7
            and (vault -> 'recoveryEnvelope') ?& array['version', 'algorithm', 'kdf', 'iterations', 'salt', 'iv', 'ciphertext']
            and vault -> 'recoveryEnvelope' ->> 'version' = '1'
            and vault -> 'recoveryEnvelope' ->> 'algorithm' = 'AES-GCM-256'
            and vault -> 'recoveryEnvelope' ->> 'kdf' = 'PBKDF2-SHA256'
            and vault -> 'recoveryEnvelope' ->> 'iterations' = '600000'
            and vault -> 'recoveryEnvelope' ->> 'salt' ~ '^[A-Za-z0-9_-]{22}

  constraint user_crypto_private_keys_envelope_shape check (
    jsonb_typeof(encrypted_private_key) = 'object'
    and jsonb_object_length(encrypted_private_key) = 4
    and encrypted_private_key ?& array['version', 'algorithm', 'iv', 'ciphertext']
    and encrypted_private_key ->> 'version' = '1'
    and encrypted_private_key ->> 'algorithm' = 'AES-GCM-256'
    and encrypted_private_key ->> 'iv' ~ '^[A-Za-z0-9_-]{16}$'
    and encrypted_private_key ->> 'ciphertext' ~ '^[A-Za-z0-9_-]{22,}$'
  )
);

alter table public.user_crypto_private_keys enable row level security;

revoke all on table public.user_crypto_private_keys from public, anon, authenticated, service_role;
grant select, insert on table public.user_crypto_private_keys to authenticated;
grant update (vault) on table public.user_crypto_private_keys to authenticated;

create policy user_crypto_private_keys_select_own
  on public.user_crypto_private_keys
  for select
  to authenticated
  using ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_insert_own
  on public.user_crypto_private_keys
  for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_update_own_vault
  on public.user_crypto_private_keys
  for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);


create table public.couple_member_public_keys (
  couple_id uuid not null,
  user_id uuid not null,
  key_version smallint not null default 1 check (key_version = 1),
  curve text not null default 'P-256' check (curve = 'P-256'),
  public_key jsonb not null,
  fingerprint char(64) not null,
  created_at timestamptz not null default now(),

  primary key (couple_id, user_id),
  constraint couple_member_public_keys_member_fk
    foreign key (couple_id, user_id)
    references public.couple_members(couple_id, user_id)
    on delete restrict,

  constraint couple_member_public_keys_jwk_shape check (
    jsonb_typeof(public_key) = 'object'
    and jsonb_object_length(public_key) = 4
    and public_key ?& array['kty', 'crv', 'x', 'y']
    and public_key ->> 'kty' = 'EC'
    and public_key ->> 'crv' = 'P-256'
    and public_key ->> 'x' ~ '^[A-Za-z0-9_-]{43}$'
    and public_key ->> 'y' ~ '^[A-Za-z0-9_-]{43}$'
  ),
  constraint couple_member_public_keys_fingerprint_shape
    check (fingerprint ~ '^[A-F0-9]{64}$')
);

alter table public.couple_member_public_keys enable row level security;

revoke all on table public.couple_member_public_keys from public, anon, authenticated, service_role;
grant select, insert on table public.couple_member_public_keys to authenticated;

create policy couple_member_public_keys_select_active_members
  on public.couple_member_public_keys
  for select
  to authenticated
  using ((select private.is_active_couple_member(couple_id)));

create policy couple_member_public_keys_insert_own_active_membership
  on public.couple_member_public_keys
  for insert
  to authenticated
  with check (
    (select auth.uid()) = user_id
    and (select private.is_active_couple_member(couple_id))
  );

commit;

-- Validação obrigatória antes de aplicar:
-- * testar SELECT/INSERT/UPDATE com dois usuários de teste e um usuário sem vínculo;
-- * confirmar que o participante A não lê o cofre do participante B;
-- * confirmar que ambos leem as duas chaves públicas do próprio casal;
-- * confirmar que usuário externo não lê nem insere chave pública;
-- * confirmar que UPDATE de encrypted_private_key e DELETE são negados;
-- * confirmar que update de vault só afeta a própria linha;
-- * executar Supabase Security Advisors após a migração.

            and vault -> 'recoveryEnvelope' ->> 'iv' ~ '^[A-Za-z0-9_-]{16}

  constraint user_crypto_private_keys_envelope_shape check (
    jsonb_typeof(encrypted_private_key) = 'object'
    and jsonb_object_length(encrypted_private_key) = 4
    and encrypted_private_key ?& array['version', 'algorithm', 'iv', 'ciphertext']
    and encrypted_private_key ->> 'version' = '1'
    and encrypted_private_key ->> 'algorithm' = 'AES-GCM-256'
    and encrypted_private_key ->> 'iv' ~ '^[A-Za-z0-9_-]{16}$'
    and encrypted_private_key ->> 'ciphertext' ~ '^[A-Za-z0-9_-]{22,}$'
  )
);

alter table public.user_crypto_private_keys enable row level security;

revoke all on table public.user_crypto_private_keys from public, anon, authenticated, service_role;
grant select, insert on table public.user_crypto_private_keys to authenticated;
grant update (vault) on table public.user_crypto_private_keys to authenticated;

create policy user_crypto_private_keys_select_own
  on public.user_crypto_private_keys
  for select
  to authenticated
  using ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_insert_own
  on public.user_crypto_private_keys
  for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_update_own_vault
  on public.user_crypto_private_keys
  for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);


create table public.couple_member_public_keys (
  couple_id uuid not null,
  user_id uuid not null,
  key_version smallint not null default 1 check (key_version = 1),
  curve text not null default 'P-256' check (curve = 'P-256'),
  public_key jsonb not null,
  fingerprint char(64) not null,
  created_at timestamptz not null default now(),

  primary key (couple_id, user_id),
  constraint couple_member_public_keys_member_fk
    foreign key (couple_id, user_id)
    references public.couple_members(couple_id, user_id)
    on delete restrict,

  constraint couple_member_public_keys_jwk_shape check (
    jsonb_typeof(public_key) = 'object'
    and jsonb_object_length(public_key) = 4
    and public_key ?& array['kty', 'crv', 'x', 'y']
    and public_key ->> 'kty' = 'EC'
    and public_key ->> 'crv' = 'P-256'
    and public_key ->> 'x' ~ '^[A-Za-z0-9_-]{43}$'
    and public_key ->> 'y' ~ '^[A-Za-z0-9_-]{43}$'
  ),
  constraint couple_member_public_keys_fingerprint_shape
    check (fingerprint ~ '^[A-F0-9]{64}$')
);

alter table public.couple_member_public_keys enable row level security;

revoke all on table public.couple_member_public_keys from public, anon, authenticated, service_role;
grant select, insert on table public.couple_member_public_keys to authenticated;

create policy couple_member_public_keys_select_active_members
  on public.couple_member_public_keys
  for select
  to authenticated
  using ((select private.is_active_couple_member(couple_id)));

create policy couple_member_public_keys_insert_own_active_membership
  on public.couple_member_public_keys
  for insert
  to authenticated
  with check (
    (select auth.uid()) = user_id
    and (select private.is_active_couple_member(couple_id))
  );

commit;

-- Validação obrigatória antes de aplicar:
-- * testar SELECT/INSERT/UPDATE com dois usuários de teste e um usuário sem vínculo;
-- * confirmar que o participante A não lê o cofre do participante B;
-- * confirmar que ambos leem as duas chaves públicas do próprio casal;
-- * confirmar que usuário externo não lê nem insere chave pública;
-- * confirmar que UPDATE de encrypted_private_key e DELETE são negados;
-- * confirmar que update de vault só afeta a própria linha;
-- * executar Supabase Security Advisors após a migração.

            and vault -> 'recoveryEnvelope' ->> 'ciphertext' ~ '^[A-Za-z0-9_-]{64}

  constraint user_crypto_private_keys_envelope_shape check (
    jsonb_typeof(encrypted_private_key) = 'object'
    and jsonb_object_length(encrypted_private_key) = 4
    and encrypted_private_key ?& array['version', 'algorithm', 'iv', 'ciphertext']
    and encrypted_private_key ->> 'version' = '1'
    and encrypted_private_key ->> 'algorithm' = 'AES-GCM-256'
    and encrypted_private_key ->> 'iv' ~ '^[A-Za-z0-9_-]{16}$'
    and encrypted_private_key ->> 'ciphertext' ~ '^[A-Za-z0-9_-]{22,}$'
  )
);

alter table public.user_crypto_private_keys enable row level security;

revoke all on table public.user_crypto_private_keys from public, anon, authenticated, service_role;
grant select, insert on table public.user_crypto_private_keys to authenticated;
grant update (vault) on table public.user_crypto_private_keys to authenticated;

create policy user_crypto_private_keys_select_own
  on public.user_crypto_private_keys
  for select
  to authenticated
  using ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_insert_own
  on public.user_crypto_private_keys
  for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_update_own_vault
  on public.user_crypto_private_keys
  for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);


create table public.couple_member_public_keys (
  couple_id uuid not null,
  user_id uuid not null,
  key_version smallint not null default 1 check (key_version = 1),
  curve text not null default 'P-256' check (curve = 'P-256'),
  public_key jsonb not null,
  fingerprint char(64) not null,
  created_at timestamptz not null default now(),

  primary key (couple_id, user_id),
  constraint couple_member_public_keys_member_fk
    foreign key (couple_id, user_id)
    references public.couple_members(couple_id, user_id)
    on delete restrict,

  constraint couple_member_public_keys_jwk_shape check (
    jsonb_typeof(public_key) = 'object'
    and jsonb_object_length(public_key) = 4
    and public_key ?& array['kty', 'crv', 'x', 'y']
    and public_key ->> 'kty' = 'EC'
    and public_key ->> 'crv' = 'P-256'
    and public_key ->> 'x' ~ '^[A-Za-z0-9_-]{43}$'
    and public_key ->> 'y' ~ '^[A-Za-z0-9_-]{43}$'
  ),
  constraint couple_member_public_keys_fingerprint_shape
    check (fingerprint ~ '^[A-F0-9]{64}$')
);

alter table public.couple_member_public_keys enable row level security;

revoke all on table public.couple_member_public_keys from public, anon, authenticated, service_role;
grant select, insert on table public.couple_member_public_keys to authenticated;

create policy couple_member_public_keys_select_active_members
  on public.couple_member_public_keys
  for select
  to authenticated
  using ((select private.is_active_couple_member(couple_id)));

create policy couple_member_public_keys_insert_own_active_membership
  on public.couple_member_public_keys
  for insert
  to authenticated
  with check (
    (select auth.uid()) = user_id
    and (select private.is_active_couple_member(couple_id))
  );

commit;

-- Validação obrigatória antes de aplicar:
-- * testar SELECT/INSERT/UPDATE com dois usuários de teste e um usuário sem vínculo;
-- * confirmar que o participante A não lê o cofre do participante B;
-- * confirmar que ambos leem as duas chaves públicas do próprio casal;
-- * confirmar que usuário externo não lê nem insere chave pública;
-- * confirmar que UPDATE de encrypted_private_key e DELETE são negados;
-- * confirmar que update de vault só afeta a própria linha;
-- * executar Supabase Security Advisors após a migração.

        end
    end
  ),

  constraint user_crypto_private_keys_envelope_shape check (
    jsonb_typeof(encrypted_private_key) = 'object'
    and jsonb_object_length(encrypted_private_key) = 4
    and encrypted_private_key ?& array['version', 'algorithm', 'iv', 'ciphertext']
    and encrypted_private_key ->> 'version' = '1'
    and encrypted_private_key ->> 'algorithm' = 'AES-GCM-256'
    and encrypted_private_key ->> 'iv' ~ '^[A-Za-z0-9_-]{16}$'
    and encrypted_private_key ->> 'ciphertext' ~ '^[A-Za-z0-9_-]{22,}$'
  )
);

alter table public.user_crypto_private_keys enable row level security;

revoke all on table public.user_crypto_private_keys from public, anon, authenticated, service_role;
grant select, insert on table public.user_crypto_private_keys to authenticated;
grant update (vault) on table public.user_crypto_private_keys to authenticated;

create policy user_crypto_private_keys_select_own
  on public.user_crypto_private_keys
  for select
  to authenticated
  using ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_insert_own
  on public.user_crypto_private_keys
  for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_update_own_vault
  on public.user_crypto_private_keys
  for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);


create table public.couple_member_public_keys (
  couple_id uuid not null,
  user_id uuid not null,
  key_version smallint not null default 1 check (key_version = 1),
  curve text not null default 'P-256' check (curve = 'P-256'),
  public_key jsonb not null,
  fingerprint char(64) not null,
  created_at timestamptz not null default now(),

  primary key (couple_id, user_id),
  constraint couple_member_public_keys_member_fk
    foreign key (couple_id, user_id)
    references public.couple_members(couple_id, user_id)
    on delete restrict,

  constraint couple_member_public_keys_jwk_shape check (
    jsonb_typeof(public_key) = 'object'
    and jsonb_object_length(public_key) = 4
    and public_key ?& array['kty', 'crv', 'x', 'y']
    and public_key ->> 'kty' = 'EC'
    and public_key ->> 'crv' = 'P-256'
    and public_key ->> 'x' ~ '^[A-Za-z0-9_-]{43}$'
    and public_key ->> 'y' ~ '^[A-Za-z0-9_-]{43}$'
  ),
  constraint couple_member_public_keys_fingerprint_shape
    check (fingerprint ~ '^[A-F0-9]{64}$')
);

alter table public.couple_member_public_keys enable row level security;

revoke all on table public.couple_member_public_keys from public, anon, authenticated, service_role;
grant select, insert on table public.couple_member_public_keys to authenticated;

create policy couple_member_public_keys_select_active_members
  on public.couple_member_public_keys
  for select
  to authenticated
  using ((select private.is_active_couple_member(couple_id)));

create policy couple_member_public_keys_insert_own_active_membership
  on public.couple_member_public_keys
  for insert
  to authenticated
  with check (
    (select auth.uid()) = user_id
    and (select private.is_active_couple_member(couple_id))
  );

commit;

-- Validação obrigatória antes de aplicar:
-- * testar SELECT/INSERT/UPDATE com dois usuários de teste e um usuário sem vínculo;
-- * confirmar que o participante A não lê o cofre do participante B;
-- * confirmar que ambos leem as duas chaves públicas do próprio casal;
-- * confirmar que usuário externo não lê nem insere chave pública;
-- * confirmar que UPDATE de encrypted_private_key e DELETE são negados;
-- * confirmar que update de vault só afeta a própria linha;
-- * executar Supabase Security Advisors após a migração.

    end
  )
);

alter table public.user_crypto_private_keys enable row level security;

revoke all on table public.user_crypto_private_keys from public, anon, authenticated, service_role;
grant select, insert on table public.user_crypto_private_keys to authenticated;
grant update (vault) on table public.user_crypto_private_keys to authenticated;

create policy user_crypto_private_keys_select_own
  on public.user_crypto_private_keys
  for select
  to authenticated
  using ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_insert_own
  on public.user_crypto_private_keys
  for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_update_own_vault
  on public.user_crypto_private_keys
  for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);


create table public.couple_member_public_keys (
  couple_id uuid not null,
  user_id uuid not null,
  key_version smallint not null default 1 check (key_version = 1),
  curve text not null default 'P-256' check (curve = 'P-256'),
  public_key jsonb not null,
  fingerprint char(64) not null,
  created_at timestamptz not null default now(),

  primary key (couple_id, user_id),
  constraint couple_member_public_keys_member_fk
    foreign key (couple_id, user_id)
    references public.couple_members(couple_id, user_id)
    on delete restrict,

  constraint couple_member_public_keys_jwk_shape check (
    jsonb_typeof(public_key) = 'object'
    and jsonb_object_length(public_key) = 4
    and public_key ?& array['kty', 'crv', 'x', 'y']
    and public_key ->> 'kty' = 'EC'
    and public_key ->> 'crv' = 'P-256'
    and public_key ->> 'x' ~ '^[A-Za-z0-9_-]{43}$'
    and public_key ->> 'y' ~ '^[A-Za-z0-9_-]{43}$'
  ),
  constraint couple_member_public_keys_fingerprint_shape
    check (fingerprint ~ '^[A-F0-9]{64}$')
);

alter table public.couple_member_public_keys enable row level security;

revoke all on table public.couple_member_public_keys from public, anon, authenticated, service_role;
grant select, insert on table public.couple_member_public_keys to authenticated;

create policy couple_member_public_keys_select_active_members
  on public.couple_member_public_keys
  for select
  to authenticated
  using ((select private.is_active_couple_member(couple_id)));

create policy couple_member_public_keys_insert_own_active_membership
  on public.couple_member_public_keys
  for insert
  to authenticated
  with check (
    (select auth.uid()) = user_id
    and (select private.is_active_couple_member(couple_id))
  );

commit;

-- Validação obrigatória antes de aplicar:
-- * testar SELECT/INSERT/UPDATE com dois usuários de teste e um usuário sem vínculo;
-- * confirmar que o participante A não lê o cofre do participante B;
-- * confirmar que ambos leem as duas chaves públicas do próprio casal;
-- * confirmar que usuário externo não lê nem insere chave pública;
-- * confirmar que UPDATE de encrypted_private_key e DELETE são negados;
-- * confirmar que update de vault só afeta a própria linha;
-- * executar Supabase Security Advisors após a migração.

            and vault -> 'passwordEnvelope' ->> 'iv' ~ '^[A-Za-z0-9_-]{16}

  constraint user_crypto_private_keys_envelope_shape check (
    jsonb_typeof(encrypted_private_key) = 'object'
    and jsonb_object_length(encrypted_private_key) = 4
    and encrypted_private_key ?& array['version', 'algorithm', 'iv', 'ciphertext']
    and encrypted_private_key ->> 'version' = '1'
    and encrypted_private_key ->> 'algorithm' = 'AES-GCM-256'
    and encrypted_private_key ->> 'iv' ~ '^[A-Za-z0-9_-]{16}$'
    and encrypted_private_key ->> 'ciphertext' ~ '^[A-Za-z0-9_-]{22,}$'
  )
);

alter table public.user_crypto_private_keys enable row level security;

revoke all on table public.user_crypto_private_keys from public, anon, authenticated, service_role;
grant select, insert on table public.user_crypto_private_keys to authenticated;
grant update (vault) on table public.user_crypto_private_keys to authenticated;

create policy user_crypto_private_keys_select_own
  on public.user_crypto_private_keys
  for select
  to authenticated
  using ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_insert_own
  on public.user_crypto_private_keys
  for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_update_own_vault
  on public.user_crypto_private_keys
  for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);


create table public.couple_member_public_keys (
  couple_id uuid not null,
  user_id uuid not null,
  key_version smallint not null default 1 check (key_version = 1),
  curve text not null default 'P-256' check (curve = 'P-256'),
  public_key jsonb not null,
  fingerprint char(64) not null,
  created_at timestamptz not null default now(),

  primary key (couple_id, user_id),
  constraint couple_member_public_keys_member_fk
    foreign key (couple_id, user_id)
    references public.couple_members(couple_id, user_id)
    on delete restrict,

  constraint couple_member_public_keys_jwk_shape check (
    jsonb_typeof(public_key) = 'object'
    and jsonb_object_length(public_key) = 4
    and public_key ?& array['kty', 'crv', 'x', 'y']
    and public_key ->> 'kty' = 'EC'
    and public_key ->> 'crv' = 'P-256'
    and public_key ->> 'x' ~ '^[A-Za-z0-9_-]{43}$'
    and public_key ->> 'y' ~ '^[A-Za-z0-9_-]{43}$'
  ),
  constraint couple_member_public_keys_fingerprint_shape
    check (fingerprint ~ '^[A-F0-9]{64}$')
);

alter table public.couple_member_public_keys enable row level security;

revoke all on table public.couple_member_public_keys from public, anon, authenticated, service_role;
grant select, insert on table public.couple_member_public_keys to authenticated;

create policy couple_member_public_keys_select_active_members
  on public.couple_member_public_keys
  for select
  to authenticated
  using ((select private.is_active_couple_member(couple_id)));

create policy couple_member_public_keys_insert_own_active_membership
  on public.couple_member_public_keys
  for insert
  to authenticated
  with check (
    (select auth.uid()) = user_id
    and (select private.is_active_couple_member(couple_id))
  );

commit;

-- Validação obrigatória antes de aplicar:
-- * testar SELECT/INSERT/UPDATE com dois usuários de teste e um usuário sem vínculo;
-- * confirmar que o participante A não lê o cofre do participante B;
-- * confirmar que ambos leem as duas chaves públicas do próprio casal;
-- * confirmar que usuário externo não lê nem insere chave pública;
-- * confirmar que UPDATE de encrypted_private_key e DELETE são negados;
-- * confirmar que update de vault só afeta a própria linha;
-- * executar Supabase Security Advisors após a migração.

            and vault -> 'passwordEnvelope' ->> 'ciphertext' ~ '^[A-Za-z0-9_-]{64}

  constraint user_crypto_private_keys_envelope_shape check (
    jsonb_typeof(encrypted_private_key) = 'object'
    and jsonb_object_length(encrypted_private_key) = 4
    and encrypted_private_key ?& array['version', 'algorithm', 'iv', 'ciphertext']
    and encrypted_private_key ->> 'version' = '1'
    and encrypted_private_key ->> 'algorithm' = 'AES-GCM-256'
    and encrypted_private_key ->> 'iv' ~ '^[A-Za-z0-9_-]{16}$'
    and encrypted_private_key ->> 'ciphertext' ~ '^[A-Za-z0-9_-]{22,}$'
  )
);

alter table public.user_crypto_private_keys enable row level security;

revoke all on table public.user_crypto_private_keys from public, anon, authenticated, service_role;
grant select, insert on table public.user_crypto_private_keys to authenticated;
grant update (vault) on table public.user_crypto_private_keys to authenticated;

create policy user_crypto_private_keys_select_own
  on public.user_crypto_private_keys
  for select
  to authenticated
  using ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_insert_own
  on public.user_crypto_private_keys
  for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_update_own_vault
  on public.user_crypto_private_keys
  for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);


create table public.couple_member_public_keys (
  couple_id uuid not null,
  user_id uuid not null,
  key_version smallint not null default 1 check (key_version = 1),
  curve text not null default 'P-256' check (curve = 'P-256'),
  public_key jsonb not null,
  fingerprint char(64) not null,
  created_at timestamptz not null default now(),

  primary key (couple_id, user_id),
  constraint couple_member_public_keys_member_fk
    foreign key (couple_id, user_id)
    references public.couple_members(couple_id, user_id)
    on delete restrict,

  constraint couple_member_public_keys_jwk_shape check (
    jsonb_typeof(public_key) = 'object'
    and jsonb_object_length(public_key) = 4
    and public_key ?& array['kty', 'crv', 'x', 'y']
    and public_key ->> 'kty' = 'EC'
    and public_key ->> 'crv' = 'P-256'
    and public_key ->> 'x' ~ '^[A-Za-z0-9_-]{43}$'
    and public_key ->> 'y' ~ '^[A-Za-z0-9_-]{43}$'
  ),
  constraint couple_member_public_keys_fingerprint_shape
    check (fingerprint ~ '^[A-F0-9]{64}$')
);

alter table public.couple_member_public_keys enable row level security;

revoke all on table public.couple_member_public_keys from public, anon, authenticated, service_role;
grant select, insert on table public.couple_member_public_keys to authenticated;

create policy couple_member_public_keys_select_active_members
  on public.couple_member_public_keys
  for select
  to authenticated
  using ((select private.is_active_couple_member(couple_id)));

create policy couple_member_public_keys_insert_own_active_membership
  on public.couple_member_public_keys
  for insert
  to authenticated
  with check (
    (select auth.uid()) = user_id
    and (select private.is_active_couple_member(couple_id))
  );

commit;

-- Validação obrigatória antes de aplicar:
-- * testar SELECT/INSERT/UPDATE com dois usuários de teste e um usuário sem vínculo;
-- * confirmar que o participante A não lê o cofre do participante B;
-- * confirmar que ambos leem as duas chaves públicas do próprio casal;
-- * confirmar que usuário externo não lê nem insere chave pública;
-- * confirmar que UPDATE de encrypted_private_key e DELETE são negados;
-- * confirmar que update de vault só afeta a própria linha;
-- * executar Supabase Security Advisors após a migração.

        end
        and case
          when jsonb_typeof(vault -> 'recoveryEnvelope') <> 'object' then false
          else
            jsonb_object_length(vault -> 'recoveryEnvelope') = 7
            and (vault -> 'recoveryEnvelope') ?& array['version', 'algorithm', 'kdf', 'iterations', 'salt', 'iv', 'ciphertext']
            and vault -> 'recoveryEnvelope' ->> 'version' = '1'
            and vault -> 'recoveryEnvelope' ->> 'algorithm' = 'AES-GCM-256'
            and vault -> 'recoveryEnvelope' ->> 'kdf' = 'PBKDF2-SHA256'
            and vault -> 'recoveryEnvelope' ->> 'iterations' = '600000'
            and vault -> 'recoveryEnvelope' ->> 'salt' ~ '^[A-Za-z0-9_-]{22}

  constraint user_crypto_private_keys_envelope_shape check (
    jsonb_typeof(encrypted_private_key) = 'object'
    and jsonb_object_length(encrypted_private_key) = 4
    and encrypted_private_key ?& array['version', 'algorithm', 'iv', 'ciphertext']
    and encrypted_private_key ->> 'version' = '1'
    and encrypted_private_key ->> 'algorithm' = 'AES-GCM-256'
    and encrypted_private_key ->> 'iv' ~ '^[A-Za-z0-9_-]{16}$'
    and encrypted_private_key ->> 'ciphertext' ~ '^[A-Za-z0-9_-]{22,}$'
  )
);

alter table public.user_crypto_private_keys enable row level security;

revoke all on table public.user_crypto_private_keys from public, anon, authenticated, service_role;
grant select, insert on table public.user_crypto_private_keys to authenticated;
grant update (vault) on table public.user_crypto_private_keys to authenticated;

create policy user_crypto_private_keys_select_own
  on public.user_crypto_private_keys
  for select
  to authenticated
  using ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_insert_own
  on public.user_crypto_private_keys
  for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_update_own_vault
  on public.user_crypto_private_keys
  for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);


create table public.couple_member_public_keys (
  couple_id uuid not null,
  user_id uuid not null,
  key_version smallint not null default 1 check (key_version = 1),
  curve text not null default 'P-256' check (curve = 'P-256'),
  public_key jsonb not null,
  fingerprint char(64) not null,
  created_at timestamptz not null default now(),

  primary key (couple_id, user_id),
  constraint couple_member_public_keys_member_fk
    foreign key (couple_id, user_id)
    references public.couple_members(couple_id, user_id)
    on delete restrict,

  constraint couple_member_public_keys_jwk_shape check (
    jsonb_typeof(public_key) = 'object'
    and jsonb_object_length(public_key) = 4
    and public_key ?& array['kty', 'crv', 'x', 'y']
    and public_key ->> 'kty' = 'EC'
    and public_key ->> 'crv' = 'P-256'
    and public_key ->> 'x' ~ '^[A-Za-z0-9_-]{43}$'
    and public_key ->> 'y' ~ '^[A-Za-z0-9_-]{43}$'
  ),
  constraint couple_member_public_keys_fingerprint_shape
    check (fingerprint ~ '^[A-F0-9]{64}$')
);

alter table public.couple_member_public_keys enable row level security;

revoke all on table public.couple_member_public_keys from public, anon, authenticated, service_role;
grant select, insert on table public.couple_member_public_keys to authenticated;

create policy couple_member_public_keys_select_active_members
  on public.couple_member_public_keys
  for select
  to authenticated
  using ((select private.is_active_couple_member(couple_id)));

create policy couple_member_public_keys_insert_own_active_membership
  on public.couple_member_public_keys
  for insert
  to authenticated
  with check (
    (select auth.uid()) = user_id
    and (select private.is_active_couple_member(couple_id))
  );

commit;

-- Validação obrigatória antes de aplicar:
-- * testar SELECT/INSERT/UPDATE com dois usuários de teste e um usuário sem vínculo;
-- * confirmar que o participante A não lê o cofre do participante B;
-- * confirmar que ambos leem as duas chaves públicas do próprio casal;
-- * confirmar que usuário externo não lê nem insere chave pública;
-- * confirmar que UPDATE de encrypted_private_key e DELETE são negados;
-- * confirmar que update de vault só afeta a própria linha;
-- * executar Supabase Security Advisors após a migração.

            and vault -> 'recoveryEnvelope' ->> 'iv' ~ '^[A-Za-z0-9_-]{16}

  constraint user_crypto_private_keys_envelope_shape check (
    jsonb_typeof(encrypted_private_key) = 'object'
    and jsonb_object_length(encrypted_private_key) = 4
    and encrypted_private_key ?& array['version', 'algorithm', 'iv', 'ciphertext']
    and encrypted_private_key ->> 'version' = '1'
    and encrypted_private_key ->> 'algorithm' = 'AES-GCM-256'
    and encrypted_private_key ->> 'iv' ~ '^[A-Za-z0-9_-]{16}$'
    and encrypted_private_key ->> 'ciphertext' ~ '^[A-Za-z0-9_-]{22,}$'
  )
);

alter table public.user_crypto_private_keys enable row level security;

revoke all on table public.user_crypto_private_keys from public, anon, authenticated, service_role;
grant select, insert on table public.user_crypto_private_keys to authenticated;
grant update (vault) on table public.user_crypto_private_keys to authenticated;

create policy user_crypto_private_keys_select_own
  on public.user_crypto_private_keys
  for select
  to authenticated
  using ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_insert_own
  on public.user_crypto_private_keys
  for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_update_own_vault
  on public.user_crypto_private_keys
  for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);


create table public.couple_member_public_keys (
  couple_id uuid not null,
  user_id uuid not null,
  key_version smallint not null default 1 check (key_version = 1),
  curve text not null default 'P-256' check (curve = 'P-256'),
  public_key jsonb not null,
  fingerprint char(64) not null,
  created_at timestamptz not null default now(),

  primary key (couple_id, user_id),
  constraint couple_member_public_keys_member_fk
    foreign key (couple_id, user_id)
    references public.couple_members(couple_id, user_id)
    on delete restrict,

  constraint couple_member_public_keys_jwk_shape check (
    jsonb_typeof(public_key) = 'object'
    and jsonb_object_length(public_key) = 4
    and public_key ?& array['kty', 'crv', 'x', 'y']
    and public_key ->> 'kty' = 'EC'
    and public_key ->> 'crv' = 'P-256'
    and public_key ->> 'x' ~ '^[A-Za-z0-9_-]{43}$'
    and public_key ->> 'y' ~ '^[A-Za-z0-9_-]{43}$'
  ),
  constraint couple_member_public_keys_fingerprint_shape
    check (fingerprint ~ '^[A-F0-9]{64}$')
);

alter table public.couple_member_public_keys enable row level security;

revoke all on table public.couple_member_public_keys from public, anon, authenticated, service_role;
grant select, insert on table public.couple_member_public_keys to authenticated;

create policy couple_member_public_keys_select_active_members
  on public.couple_member_public_keys
  for select
  to authenticated
  using ((select private.is_active_couple_member(couple_id)));

create policy couple_member_public_keys_insert_own_active_membership
  on public.couple_member_public_keys
  for insert
  to authenticated
  with check (
    (select auth.uid()) = user_id
    and (select private.is_active_couple_member(couple_id))
  );

commit;

-- Validação obrigatória antes de aplicar:
-- * testar SELECT/INSERT/UPDATE com dois usuários de teste e um usuário sem vínculo;
-- * confirmar que o participante A não lê o cofre do participante B;
-- * confirmar que ambos leem as duas chaves públicas do próprio casal;
-- * confirmar que usuário externo não lê nem insere chave pública;
-- * confirmar que UPDATE de encrypted_private_key e DELETE são negados;
-- * confirmar que update de vault só afeta a própria linha;
-- * executar Supabase Security Advisors após a migração.

            and vault -> 'recoveryEnvelope' ->> 'ciphertext' ~ '^[A-Za-z0-9_-]{64}

  constraint user_crypto_private_keys_envelope_shape check (
    jsonb_typeof(encrypted_private_key) = 'object'
    and jsonb_object_length(encrypted_private_key) = 4
    and encrypted_private_key ?& array['version', 'algorithm', 'iv', 'ciphertext']
    and encrypted_private_key ->> 'version' = '1'
    and encrypted_private_key ->> 'algorithm' = 'AES-GCM-256'
    and encrypted_private_key ->> 'iv' ~ '^[A-Za-z0-9_-]{16}$'
    and encrypted_private_key ->> 'ciphertext' ~ '^[A-Za-z0-9_-]{22,}$'
  )
);

alter table public.user_crypto_private_keys enable row level security;

revoke all on table public.user_crypto_private_keys from public, anon, authenticated, service_role;
grant select, insert on table public.user_crypto_private_keys to authenticated;
grant update (vault) on table public.user_crypto_private_keys to authenticated;

create policy user_crypto_private_keys_select_own
  on public.user_crypto_private_keys
  for select
  to authenticated
  using ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_insert_own
  on public.user_crypto_private_keys
  for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_update_own_vault
  on public.user_crypto_private_keys
  for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);


create table public.couple_member_public_keys (
  couple_id uuid not null,
  user_id uuid not null,
  key_version smallint not null default 1 check (key_version = 1),
  curve text not null default 'P-256' check (curve = 'P-256'),
  public_key jsonb not null,
  fingerprint char(64) not null,
  created_at timestamptz not null default now(),

  primary key (couple_id, user_id),
  constraint couple_member_public_keys_member_fk
    foreign key (couple_id, user_id)
    references public.couple_members(couple_id, user_id)
    on delete restrict,

  constraint couple_member_public_keys_jwk_shape check (
    jsonb_typeof(public_key) = 'object'
    and jsonb_object_length(public_key) = 4
    and public_key ?& array['kty', 'crv', 'x', 'y']
    and public_key ->> 'kty' = 'EC'
    and public_key ->> 'crv' = 'P-256'
    and public_key ->> 'x' ~ '^[A-Za-z0-9_-]{43}$'
    and public_key ->> 'y' ~ '^[A-Za-z0-9_-]{43}$'
  ),
  constraint couple_member_public_keys_fingerprint_shape
    check (fingerprint ~ '^[A-F0-9]{64}$')
);

alter table public.couple_member_public_keys enable row level security;

revoke all on table public.couple_member_public_keys from public, anon, authenticated, service_role;
grant select, insert on table public.couple_member_public_keys to authenticated;

create policy couple_member_public_keys_select_active_members
  on public.couple_member_public_keys
  for select
  to authenticated
  using ((select private.is_active_couple_member(couple_id)));

create policy couple_member_public_keys_insert_own_active_membership
  on public.couple_member_public_keys
  for insert
  to authenticated
  with check (
    (select auth.uid()) = user_id
    and (select private.is_active_couple_member(couple_id))
  );

commit;

-- Validação obrigatória antes de aplicar:
-- * testar SELECT/INSERT/UPDATE com dois usuários de teste e um usuário sem vínculo;
-- * confirmar que o participante A não lê o cofre do participante B;
-- * confirmar que ambos leem as duas chaves públicas do próprio casal;
-- * confirmar que usuário externo não lê nem insere chave pública;
-- * confirmar que UPDATE de encrypted_private_key e DELETE são negados;
-- * confirmar que update de vault só afeta a própria linha;
-- * executar Supabase Security Advisors após a migração.

        end
    end
  ),

  constraint user_crypto_private_keys_envelope_shape check (
    jsonb_typeof(encrypted_private_key) = 'object'
    and jsonb_object_length(encrypted_private_key) = 4
    and encrypted_private_key ?& array['version', 'algorithm', 'iv', 'ciphertext']
    and encrypted_private_key ->> 'version' = '1'
    and encrypted_private_key ->> 'algorithm' = 'AES-GCM-256'
    and encrypted_private_key ->> 'iv' ~ '^[A-Za-z0-9_-]{16}$'
    and encrypted_private_key ->> 'ciphertext' ~ '^[A-Za-z0-9_-]{22,}$'
  )
);

alter table public.user_crypto_private_keys enable row level security;

revoke all on table public.user_crypto_private_keys from public, anon, authenticated, service_role;
grant select, insert on table public.user_crypto_private_keys to authenticated;
grant update (vault) on table public.user_crypto_private_keys to authenticated;

create policy user_crypto_private_keys_select_own
  on public.user_crypto_private_keys
  for select
  to authenticated
  using ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_insert_own
  on public.user_crypto_private_keys
  for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_update_own_vault
  on public.user_crypto_private_keys
  for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);


create table public.couple_member_public_keys (
  couple_id uuid not null,
  user_id uuid not null,
  key_version smallint not null default 1 check (key_version = 1),
  curve text not null default 'P-256' check (curve = 'P-256'),
  public_key jsonb not null,
  fingerprint char(64) not null,
  created_at timestamptz not null default now(),

  primary key (couple_id, user_id),
  constraint couple_member_public_keys_member_fk
    foreign key (couple_id, user_id)
    references public.couple_members(couple_id, user_id)
    on delete restrict,

  constraint couple_member_public_keys_jwk_shape check (
    jsonb_typeof(public_key) = 'object'
    and jsonb_object_length(public_key) = 4
    and public_key ?& array['kty', 'crv', 'x', 'y']
    and public_key ->> 'kty' = 'EC'
    and public_key ->> 'crv' = 'P-256'
    and public_key ->> 'x' ~ '^[A-Za-z0-9_-]{43}$'
    and public_key ->> 'y' ~ '^[A-Za-z0-9_-]{43}$'
  ),
  constraint couple_member_public_keys_fingerprint_shape
    check (fingerprint ~ '^[A-F0-9]{64}$')
);

alter table public.couple_member_public_keys enable row level security;

revoke all on table public.couple_member_public_keys from public, anon, authenticated, service_role;
grant select, insert on table public.couple_member_public_keys to authenticated;

create policy couple_member_public_keys_select_active_members
  on public.couple_member_public_keys
  for select
  to authenticated
  using ((select private.is_active_couple_member(couple_id)));

create policy couple_member_public_keys_insert_own_active_membership
  on public.couple_member_public_keys
  for insert
  to authenticated
  with check (
    (select auth.uid()) = user_id
    and (select private.is_active_couple_member(couple_id))
  );

commit;

-- Validação obrigatória antes de aplicar:
-- * testar SELECT/INSERT/UPDATE com dois usuários de teste e um usuário sem vínculo;
-- * confirmar que o participante A não lê o cofre do participante B;
-- * confirmar que ambos leem as duas chaves públicas do próprio casal;
-- * confirmar que usuário externo não lê nem insere chave pública;
-- * confirmar que UPDATE de encrypted_private_key e DELETE são negados;
-- * confirmar que update de vault só afeta a própria linha;
-- * executar Supabase Security Advisors após a migração.

    end
  ),
  constraint couple_member_public_keys_fingerprint_shape
    check (fingerprint ~ '^[A-F0-9]{64}$')
);

alter table public.couple_member_public_keys enable row level security;

revoke all on table public.couple_member_public_keys from public, anon, authenticated, service_role;
grant select, insert on table public.couple_member_public_keys to authenticated;

create policy couple_member_public_keys_select_active_members
  on public.couple_member_public_keys
  for select
  to authenticated
  using ((select private.is_active_couple_member(couple_id)));

create policy couple_member_public_keys_insert_own_active_membership
  on public.couple_member_public_keys
  for insert
  to authenticated
  with check (
    (select auth.uid()) = user_id
    and (select private.is_active_couple_member(couple_id))
  );

commit;

-- Validação obrigatória antes de aplicar:
-- * testar SELECT/INSERT/UPDATE com dois usuários de teste e um usuário sem vínculo;
-- * confirmar que o participante A não lê o cofre do participante B;
-- * confirmar que ambos leem as duas chaves públicas do próprio casal;
-- * confirmar que usuário externo não lê nem insere chave pública;
-- * confirmar que UPDATE de encrypted_private_key e DELETE são negados;
-- * confirmar que update de vault só afeta a própria linha;
-- * executar Supabase Security Advisors após a migração.

            and vault -> 'passwordEnvelope' ->> 'iv' ~ '^[A-Za-z0-9_-]{16}

  constraint user_crypto_private_keys_envelope_shape check (
    jsonb_typeof(encrypted_private_key) = 'object'
    and jsonb_object_length(encrypted_private_key) = 4
    and encrypted_private_key ?& array['version', 'algorithm', 'iv', 'ciphertext']
    and encrypted_private_key ->> 'version' = '1'
    and encrypted_private_key ->> 'algorithm' = 'AES-GCM-256'
    and encrypted_private_key ->> 'iv' ~ '^[A-Za-z0-9_-]{16}$'
    and encrypted_private_key ->> 'ciphertext' ~ '^[A-Za-z0-9_-]{22,}$'
  )
);

alter table public.user_crypto_private_keys enable row level security;

revoke all on table public.user_crypto_private_keys from public, anon, authenticated, service_role;
grant select, insert on table public.user_crypto_private_keys to authenticated;
grant update (vault) on table public.user_crypto_private_keys to authenticated;

create policy user_crypto_private_keys_select_own
  on public.user_crypto_private_keys
  for select
  to authenticated
  using ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_insert_own
  on public.user_crypto_private_keys
  for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_update_own_vault
  on public.user_crypto_private_keys
  for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);


create table public.couple_member_public_keys (
  couple_id uuid not null,
  user_id uuid not null,
  key_version smallint not null default 1 check (key_version = 1),
  curve text not null default 'P-256' check (curve = 'P-256'),
  public_key jsonb not null,
  fingerprint char(64) not null,
  created_at timestamptz not null default now(),

  primary key (couple_id, user_id),
  constraint couple_member_public_keys_member_fk
    foreign key (couple_id, user_id)
    references public.couple_members(couple_id, user_id)
    on delete restrict,

  constraint couple_member_public_keys_jwk_shape check (
    jsonb_typeof(public_key) = 'object'
    and jsonb_object_length(public_key) = 4
    and public_key ?& array['kty', 'crv', 'x', 'y']
    and public_key ->> 'kty' = 'EC'
    and public_key ->> 'crv' = 'P-256'
    and public_key ->> 'x' ~ '^[A-Za-z0-9_-]{43}$'
    and public_key ->> 'y' ~ '^[A-Za-z0-9_-]{43}$'
  ),
  constraint couple_member_public_keys_fingerprint_shape
    check (fingerprint ~ '^[A-F0-9]{64}$')
);

alter table public.couple_member_public_keys enable row level security;

revoke all on table public.couple_member_public_keys from public, anon, authenticated, service_role;
grant select, insert on table public.couple_member_public_keys to authenticated;

create policy couple_member_public_keys_select_active_members
  on public.couple_member_public_keys
  for select
  to authenticated
  using ((select private.is_active_couple_member(couple_id)));

create policy couple_member_public_keys_insert_own_active_membership
  on public.couple_member_public_keys
  for insert
  to authenticated
  with check (
    (select auth.uid()) = user_id
    and (select private.is_active_couple_member(couple_id))
  );

commit;

-- Validação obrigatória antes de aplicar:
-- * testar SELECT/INSERT/UPDATE com dois usuários de teste e um usuário sem vínculo;
-- * confirmar que o participante A não lê o cofre do participante B;
-- * confirmar que ambos leem as duas chaves públicas do próprio casal;
-- * confirmar que usuário externo não lê nem insere chave pública;
-- * confirmar que UPDATE de encrypted_private_key e DELETE são negados;
-- * confirmar que update de vault só afeta a própria linha;
-- * executar Supabase Security Advisors após a migração.

            and vault -> 'passwordEnvelope' ->> 'ciphertext' ~ '^[A-Za-z0-9_-]{64}

  constraint user_crypto_private_keys_envelope_shape check (
    jsonb_typeof(encrypted_private_key) = 'object'
    and jsonb_object_length(encrypted_private_key) = 4
    and encrypted_private_key ?& array['version', 'algorithm', 'iv', 'ciphertext']
    and encrypted_private_key ->> 'version' = '1'
    and encrypted_private_key ->> 'algorithm' = 'AES-GCM-256'
    and encrypted_private_key ->> 'iv' ~ '^[A-Za-z0-9_-]{16}$'
    and encrypted_private_key ->> 'ciphertext' ~ '^[A-Za-z0-9_-]{22,}$'
  )
);

alter table public.user_crypto_private_keys enable row level security;

revoke all on table public.user_crypto_private_keys from public, anon, authenticated, service_role;
grant select, insert on table public.user_crypto_private_keys to authenticated;
grant update (vault) on table public.user_crypto_private_keys to authenticated;

create policy user_crypto_private_keys_select_own
  on public.user_crypto_private_keys
  for select
  to authenticated
  using ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_insert_own
  on public.user_crypto_private_keys
  for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_update_own_vault
  on public.user_crypto_private_keys
  for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);


create table public.couple_member_public_keys (
  couple_id uuid not null,
  user_id uuid not null,
  key_version smallint not null default 1 check (key_version = 1),
  curve text not null default 'P-256' check (curve = 'P-256'),
  public_key jsonb not null,
  fingerprint char(64) not null,
  created_at timestamptz not null default now(),

  primary key (couple_id, user_id),
  constraint couple_member_public_keys_member_fk
    foreign key (couple_id, user_id)
    references public.couple_members(couple_id, user_id)
    on delete restrict,

  constraint couple_member_public_keys_jwk_shape check (
    jsonb_typeof(public_key) = 'object'
    and jsonb_object_length(public_key) = 4
    and public_key ?& array['kty', 'crv', 'x', 'y']
    and public_key ->> 'kty' = 'EC'
    and public_key ->> 'crv' = 'P-256'
    and public_key ->> 'x' ~ '^[A-Za-z0-9_-]{43}$'
    and public_key ->> 'y' ~ '^[A-Za-z0-9_-]{43}$'
  ),
  constraint couple_member_public_keys_fingerprint_shape
    check (fingerprint ~ '^[A-F0-9]{64}$')
);

alter table public.couple_member_public_keys enable row level security;

revoke all on table public.couple_member_public_keys from public, anon, authenticated, service_role;
grant select, insert on table public.couple_member_public_keys to authenticated;

create policy couple_member_public_keys_select_active_members
  on public.couple_member_public_keys
  for select
  to authenticated
  using ((select private.is_active_couple_member(couple_id)));

create policy couple_member_public_keys_insert_own_active_membership
  on public.couple_member_public_keys
  for insert
  to authenticated
  with check (
    (select auth.uid()) = user_id
    and (select private.is_active_couple_member(couple_id))
  );

commit;

-- Validação obrigatória antes de aplicar:
-- * testar SELECT/INSERT/UPDATE com dois usuários de teste e um usuário sem vínculo;
-- * confirmar que o participante A não lê o cofre do participante B;
-- * confirmar que ambos leem as duas chaves públicas do próprio casal;
-- * confirmar que usuário externo não lê nem insere chave pública;
-- * confirmar que UPDATE de encrypted_private_key e DELETE são negados;
-- * confirmar que update de vault só afeta a própria linha;
-- * executar Supabase Security Advisors após a migração.

        end
        and case
          when jsonb_typeof(vault -> 'recoveryEnvelope') <> 'object' then false
          else
            jsonb_object_length(vault -> 'recoveryEnvelope') = 7
            and (vault -> 'recoveryEnvelope') ?& array['version', 'algorithm', 'kdf', 'iterations', 'salt', 'iv', 'ciphertext']
            and vault -> 'recoveryEnvelope' ->> 'version' = '1'
            and vault -> 'recoveryEnvelope' ->> 'algorithm' = 'AES-GCM-256'
            and vault -> 'recoveryEnvelope' ->> 'kdf' = 'PBKDF2-SHA256'
            and vault -> 'recoveryEnvelope' ->> 'iterations' = '600000'
            and vault -> 'recoveryEnvelope' ->> 'salt' ~ '^[A-Za-z0-9_-]{22}

  constraint user_crypto_private_keys_envelope_shape check (
    jsonb_typeof(encrypted_private_key) = 'object'
    and jsonb_object_length(encrypted_private_key) = 4
    and encrypted_private_key ?& array['version', 'algorithm', 'iv', 'ciphertext']
    and encrypted_private_key ->> 'version' = '1'
    and encrypted_private_key ->> 'algorithm' = 'AES-GCM-256'
    and encrypted_private_key ->> 'iv' ~ '^[A-Za-z0-9_-]{16}$'
    and encrypted_private_key ->> 'ciphertext' ~ '^[A-Za-z0-9_-]{22,}$'
  )
);

alter table public.user_crypto_private_keys enable row level security;

revoke all on table public.user_crypto_private_keys from public, anon, authenticated, service_role;
grant select, insert on table public.user_crypto_private_keys to authenticated;
grant update (vault) on table public.user_crypto_private_keys to authenticated;

create policy user_crypto_private_keys_select_own
  on public.user_crypto_private_keys
  for select
  to authenticated
  using ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_insert_own
  on public.user_crypto_private_keys
  for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_update_own_vault
  on public.user_crypto_private_keys
  for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);


create table public.couple_member_public_keys (
  couple_id uuid not null,
  user_id uuid not null,
  key_version smallint not null default 1 check (key_version = 1),
  curve text not null default 'P-256' check (curve = 'P-256'),
  public_key jsonb not null,
  fingerprint char(64) not null,
  created_at timestamptz not null default now(),

  primary key (couple_id, user_id),
  constraint couple_member_public_keys_member_fk
    foreign key (couple_id, user_id)
    references public.couple_members(couple_id, user_id)
    on delete restrict,

  constraint couple_member_public_keys_jwk_shape check (
    jsonb_typeof(public_key) = 'object'
    and jsonb_object_length(public_key) = 4
    and public_key ?& array['kty', 'crv', 'x', 'y']
    and public_key ->> 'kty' = 'EC'
    and public_key ->> 'crv' = 'P-256'
    and public_key ->> 'x' ~ '^[A-Za-z0-9_-]{43}$'
    and public_key ->> 'y' ~ '^[A-Za-z0-9_-]{43}$'
  ),
  constraint couple_member_public_keys_fingerprint_shape
    check (fingerprint ~ '^[A-F0-9]{64}$')
);

alter table public.couple_member_public_keys enable row level security;

revoke all on table public.couple_member_public_keys from public, anon, authenticated, service_role;
grant select, insert on table public.couple_member_public_keys to authenticated;

create policy couple_member_public_keys_select_active_members
  on public.couple_member_public_keys
  for select
  to authenticated
  using ((select private.is_active_couple_member(couple_id)));

create policy couple_member_public_keys_insert_own_active_membership
  on public.couple_member_public_keys
  for insert
  to authenticated
  with check (
    (select auth.uid()) = user_id
    and (select private.is_active_couple_member(couple_id))
  );

commit;

-- Validação obrigatória antes de aplicar:
-- * testar SELECT/INSERT/UPDATE com dois usuários de teste e um usuário sem vínculo;
-- * confirmar que o participante A não lê o cofre do participante B;
-- * confirmar que ambos leem as duas chaves públicas do próprio casal;
-- * confirmar que usuário externo não lê nem insere chave pública;
-- * confirmar que UPDATE de encrypted_private_key e DELETE são negados;
-- * confirmar que update de vault só afeta a própria linha;
-- * executar Supabase Security Advisors após a migração.

            and vault -> 'recoveryEnvelope' ->> 'iv' ~ '^[A-Za-z0-9_-]{16}

  constraint user_crypto_private_keys_envelope_shape check (
    jsonb_typeof(encrypted_private_key) = 'object'
    and jsonb_object_length(encrypted_private_key) = 4
    and encrypted_private_key ?& array['version', 'algorithm', 'iv', 'ciphertext']
    and encrypted_private_key ->> 'version' = '1'
    and encrypted_private_key ->> 'algorithm' = 'AES-GCM-256'
    and encrypted_private_key ->> 'iv' ~ '^[A-Za-z0-9_-]{16}$'
    and encrypted_private_key ->> 'ciphertext' ~ '^[A-Za-z0-9_-]{22,}$'
  )
);

alter table public.user_crypto_private_keys enable row level security;

revoke all on table public.user_crypto_private_keys from public, anon, authenticated, service_role;
grant select, insert on table public.user_crypto_private_keys to authenticated;
grant update (vault) on table public.user_crypto_private_keys to authenticated;

create policy user_crypto_private_keys_select_own
  on public.user_crypto_private_keys
  for select
  to authenticated
  using ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_insert_own
  on public.user_crypto_private_keys
  for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_update_own_vault
  on public.user_crypto_private_keys
  for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);


create table public.couple_member_public_keys (
  couple_id uuid not null,
  user_id uuid not null,
  key_version smallint not null default 1 check (key_version = 1),
  curve text not null default 'P-256' check (curve = 'P-256'),
  public_key jsonb not null,
  fingerprint char(64) not null,
  created_at timestamptz not null default now(),

  primary key (couple_id, user_id),
  constraint couple_member_public_keys_member_fk
    foreign key (couple_id, user_id)
    references public.couple_members(couple_id, user_id)
    on delete restrict,

  constraint couple_member_public_keys_jwk_shape check (
    jsonb_typeof(public_key) = 'object'
    and jsonb_object_length(public_key) = 4
    and public_key ?& array['kty', 'crv', 'x', 'y']
    and public_key ->> 'kty' = 'EC'
    and public_key ->> 'crv' = 'P-256'
    and public_key ->> 'x' ~ '^[A-Za-z0-9_-]{43}$'
    and public_key ->> 'y' ~ '^[A-Za-z0-9_-]{43}$'
  ),
  constraint couple_member_public_keys_fingerprint_shape
    check (fingerprint ~ '^[A-F0-9]{64}$')
);

alter table public.couple_member_public_keys enable row level security;

revoke all on table public.couple_member_public_keys from public, anon, authenticated, service_role;
grant select, insert on table public.couple_member_public_keys to authenticated;

create policy couple_member_public_keys_select_active_members
  on public.couple_member_public_keys
  for select
  to authenticated
  using ((select private.is_active_couple_member(couple_id)));

create policy couple_member_public_keys_insert_own_active_membership
  on public.couple_member_public_keys
  for insert
  to authenticated
  with check (
    (select auth.uid()) = user_id
    and (select private.is_active_couple_member(couple_id))
  );

commit;

-- Validação obrigatória antes de aplicar:
-- * testar SELECT/INSERT/UPDATE com dois usuários de teste e um usuário sem vínculo;
-- * confirmar que o participante A não lê o cofre do participante B;
-- * confirmar que ambos leem as duas chaves públicas do próprio casal;
-- * confirmar que usuário externo não lê nem insere chave pública;
-- * confirmar que UPDATE de encrypted_private_key e DELETE são negados;
-- * confirmar que update de vault só afeta a própria linha;
-- * executar Supabase Security Advisors após a migração.

            and vault -> 'recoveryEnvelope' ->> 'ciphertext' ~ '^[A-Za-z0-9_-]{64}

  constraint user_crypto_private_keys_envelope_shape check (
    jsonb_typeof(encrypted_private_key) = 'object'
    and jsonb_object_length(encrypted_private_key) = 4
    and encrypted_private_key ?& array['version', 'algorithm', 'iv', 'ciphertext']
    and encrypted_private_key ->> 'version' = '1'
    and encrypted_private_key ->> 'algorithm' = 'AES-GCM-256'
    and encrypted_private_key ->> 'iv' ~ '^[A-Za-z0-9_-]{16}$'
    and encrypted_private_key ->> 'ciphertext' ~ '^[A-Za-z0-9_-]{22,}$'
  )
);

alter table public.user_crypto_private_keys enable row level security;

revoke all on table public.user_crypto_private_keys from public, anon, authenticated, service_role;
grant select, insert on table public.user_crypto_private_keys to authenticated;
grant update (vault) on table public.user_crypto_private_keys to authenticated;

create policy user_crypto_private_keys_select_own
  on public.user_crypto_private_keys
  for select
  to authenticated
  using ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_insert_own
  on public.user_crypto_private_keys
  for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_update_own_vault
  on public.user_crypto_private_keys
  for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);


create table public.couple_member_public_keys (
  couple_id uuid not null,
  user_id uuid not null,
  key_version smallint not null default 1 check (key_version = 1),
  curve text not null default 'P-256' check (curve = 'P-256'),
  public_key jsonb not null,
  fingerprint char(64) not null,
  created_at timestamptz not null default now(),

  primary key (couple_id, user_id),
  constraint couple_member_public_keys_member_fk
    foreign key (couple_id, user_id)
    references public.couple_members(couple_id, user_id)
    on delete restrict,

  constraint couple_member_public_keys_jwk_shape check (
    jsonb_typeof(public_key) = 'object'
    and jsonb_object_length(public_key) = 4
    and public_key ?& array['kty', 'crv', 'x', 'y']
    and public_key ->> 'kty' = 'EC'
    and public_key ->> 'crv' = 'P-256'
    and public_key ->> 'x' ~ '^[A-Za-z0-9_-]{43}$'
    and public_key ->> 'y' ~ '^[A-Za-z0-9_-]{43}$'
  ),
  constraint couple_member_public_keys_fingerprint_shape
    check (fingerprint ~ '^[A-F0-9]{64}$')
);

alter table public.couple_member_public_keys enable row level security;

revoke all on table public.couple_member_public_keys from public, anon, authenticated, service_role;
grant select, insert on table public.couple_member_public_keys to authenticated;

create policy couple_member_public_keys_select_active_members
  on public.couple_member_public_keys
  for select
  to authenticated
  using ((select private.is_active_couple_member(couple_id)));

create policy couple_member_public_keys_insert_own_active_membership
  on public.couple_member_public_keys
  for insert
  to authenticated
  with check (
    (select auth.uid()) = user_id
    and (select private.is_active_couple_member(couple_id))
  );

commit;

-- Validação obrigatória antes de aplicar:
-- * testar SELECT/INSERT/UPDATE com dois usuários de teste e um usuário sem vínculo;
-- * confirmar que o participante A não lê o cofre do participante B;
-- * confirmar que ambos leem as duas chaves públicas do próprio casal;
-- * confirmar que usuário externo não lê nem insere chave pública;
-- * confirmar que UPDATE de encrypted_private_key e DELETE são negados;
-- * confirmar que update de vault só afeta a própria linha;
-- * executar Supabase Security Advisors após a migração.

        end
    end
  ),

  constraint user_crypto_private_keys_envelope_shape check (
    jsonb_typeof(encrypted_private_key) = 'object'
    and jsonb_object_length(encrypted_private_key) = 4
    and encrypted_private_key ?& array['version', 'algorithm', 'iv', 'ciphertext']
    and encrypted_private_key ->> 'version' = '1'
    and encrypted_private_key ->> 'algorithm' = 'AES-GCM-256'
    and encrypted_private_key ->> 'iv' ~ '^[A-Za-z0-9_-]{16}$'
    and encrypted_private_key ->> 'ciphertext' ~ '^[A-Za-z0-9_-]{22,}$'
  )
);

alter table public.user_crypto_private_keys enable row level security;

revoke all on table public.user_crypto_private_keys from public, anon, authenticated, service_role;
grant select, insert on table public.user_crypto_private_keys to authenticated;
grant update (vault) on table public.user_crypto_private_keys to authenticated;

create policy user_crypto_private_keys_select_own
  on public.user_crypto_private_keys
  for select
  to authenticated
  using ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_insert_own
  on public.user_crypto_private_keys
  for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_update_own_vault
  on public.user_crypto_private_keys
  for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);


create table public.couple_member_public_keys (
  couple_id uuid not null,
  user_id uuid not null,
  key_version smallint not null default 1 check (key_version = 1),
  curve text not null default 'P-256' check (curve = 'P-256'),
  public_key jsonb not null,
  fingerprint char(64) not null,
  created_at timestamptz not null default now(),

  primary key (couple_id, user_id),
  constraint couple_member_public_keys_member_fk
    foreign key (couple_id, user_id)
    references public.couple_members(couple_id, user_id)
    on delete restrict,

  constraint couple_member_public_keys_jwk_shape check (
    jsonb_typeof(public_key) = 'object'
    and jsonb_object_length(public_key) = 4
    and public_key ?& array['kty', 'crv', 'x', 'y']
    and public_key ->> 'kty' = 'EC'
    and public_key ->> 'crv' = 'P-256'
    and public_key ->> 'x' ~ '^[A-Za-z0-9_-]{43}$'
    and public_key ->> 'y' ~ '^[A-Za-z0-9_-]{43}$'
  ),
  constraint couple_member_public_keys_fingerprint_shape
    check (fingerprint ~ '^[A-F0-9]{64}$')
);

alter table public.couple_member_public_keys enable row level security;

revoke all on table public.couple_member_public_keys from public, anon, authenticated, service_role;
grant select, insert on table public.couple_member_public_keys to authenticated;

create policy couple_member_public_keys_select_active_members
  on public.couple_member_public_keys
  for select
  to authenticated
  using ((select private.is_active_couple_member(couple_id)));

create policy couple_member_public_keys_insert_own_active_membership
  on public.couple_member_public_keys
  for insert
  to authenticated
  with check (
    (select auth.uid()) = user_id
    and (select private.is_active_couple_member(couple_id))
  );

commit;

-- Validação obrigatória antes de aplicar:
-- * testar SELECT/INSERT/UPDATE com dois usuários de teste e um usuário sem vínculo;
-- * confirmar que o participante A não lê o cofre do participante B;
-- * confirmar que ambos leem as duas chaves públicas do próprio casal;
-- * confirmar que usuário externo não lê nem insere chave pública;
-- * confirmar que UPDATE de encrypted_private_key e DELETE são negados;
-- * confirmar que update de vault só afeta a própria linha;
-- * executar Supabase Security Advisors após a migração.

        and encrypted_private_key ->> 'ciphertext' ~ '^[A-Za-z0-9_-]{22,}
);

alter table public.user_crypto_private_keys enable row level security;

revoke all on table public.user_crypto_private_keys from public, anon, authenticated, service_role;
grant select, insert on table public.user_crypto_private_keys to authenticated;
grant update (vault) on table public.user_crypto_private_keys to authenticated;

create policy user_crypto_private_keys_select_own
  on public.user_crypto_private_keys
  for select
  to authenticated
  using ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_insert_own
  on public.user_crypto_private_keys
  for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_update_own_vault
  on public.user_crypto_private_keys
  for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);


create table public.couple_member_public_keys (
  couple_id uuid not null,
  user_id uuid not null,
  key_version smallint not null default 1 check (key_version = 1),
  curve text not null default 'P-256' check (curve = 'P-256'),
  public_key jsonb not null,
  fingerprint char(64) not null,
  created_at timestamptz not null default now(),

  primary key (couple_id, user_id),
  constraint couple_member_public_keys_member_fk
    foreign key (couple_id, user_id)
    references public.couple_members(couple_id, user_id)
    on delete restrict,

  constraint couple_member_public_keys_jwk_shape check (
    jsonb_typeof(public_key) = 'object'
    and jsonb_object_length(public_key) = 4
    and public_key ?& array['kty', 'crv', 'x', 'y']
    and public_key ->> 'kty' = 'EC'
    and public_key ->> 'crv' = 'P-256'
    and public_key ->> 'x' ~ '^[A-Za-z0-9_-]{43}$'
    and public_key ->> 'y' ~ '^[A-Za-z0-9_-]{43}$'
  ),
  constraint couple_member_public_keys_fingerprint_shape
    check (fingerprint ~ '^[A-F0-9]{64}$')
);

alter table public.couple_member_public_keys enable row level security;

revoke all on table public.couple_member_public_keys from public, anon, authenticated, service_role;
grant select, insert on table public.couple_member_public_keys to authenticated;

create policy couple_member_public_keys_select_active_members
  on public.couple_member_public_keys
  for select
  to authenticated
  using ((select private.is_active_couple_member(couple_id)));

create policy couple_member_public_keys_insert_own_active_membership
  on public.couple_member_public_keys
  for insert
  to authenticated
  with check (
    (select auth.uid()) = user_id
    and (select private.is_active_couple_member(couple_id))
  );

commit;

-- Validação obrigatória antes de aplicar:
-- * testar SELECT/INSERT/UPDATE com dois usuários de teste e um usuário sem vínculo;
-- * confirmar que o participante A não lê o cofre do participante B;
-- * confirmar que ambos leem as duas chaves públicas do próprio casal;
-- * confirmar que usuário externo não lê nem insere chave pública;
-- * confirmar que UPDATE de encrypted_private_key e DELETE são negados;
-- * confirmar que update de vault só afeta a própria linha;
-- * executar Supabase Security Advisors após a migração.

            and vault -> 'passwordEnvelope' ->> 'iv' ~ '^[A-Za-z0-9_-]{16}

  constraint user_crypto_private_keys_envelope_shape check (
    jsonb_typeof(encrypted_private_key) = 'object'
    and jsonb_object_length(encrypted_private_key) = 4
    and encrypted_private_key ?& array['version', 'algorithm', 'iv', 'ciphertext']
    and encrypted_private_key ->> 'version' = '1'
    and encrypted_private_key ->> 'algorithm' = 'AES-GCM-256'
    and encrypted_private_key ->> 'iv' ~ '^[A-Za-z0-9_-]{16}$'
    and encrypted_private_key ->> 'ciphertext' ~ '^[A-Za-z0-9_-]{22,}$'
  )
);

alter table public.user_crypto_private_keys enable row level security;

revoke all on table public.user_crypto_private_keys from public, anon, authenticated, service_role;
grant select, insert on table public.user_crypto_private_keys to authenticated;
grant update (vault) on table public.user_crypto_private_keys to authenticated;

create policy user_crypto_private_keys_select_own
  on public.user_crypto_private_keys
  for select
  to authenticated
  using ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_insert_own
  on public.user_crypto_private_keys
  for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_update_own_vault
  on public.user_crypto_private_keys
  for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);


create table public.couple_member_public_keys (
  couple_id uuid not null,
  user_id uuid not null,
  key_version smallint not null default 1 check (key_version = 1),
  curve text not null default 'P-256' check (curve = 'P-256'),
  public_key jsonb not null,
  fingerprint char(64) not null,
  created_at timestamptz not null default now(),

  primary key (couple_id, user_id),
  constraint couple_member_public_keys_member_fk
    foreign key (couple_id, user_id)
    references public.couple_members(couple_id, user_id)
    on delete restrict,

  constraint couple_member_public_keys_jwk_shape check (
    jsonb_typeof(public_key) = 'object'
    and jsonb_object_length(public_key) = 4
    and public_key ?& array['kty', 'crv', 'x', 'y']
    and public_key ->> 'kty' = 'EC'
    and public_key ->> 'crv' = 'P-256'
    and public_key ->> 'x' ~ '^[A-Za-z0-9_-]{43}$'
    and public_key ->> 'y' ~ '^[A-Za-z0-9_-]{43}$'
  ),
  constraint couple_member_public_keys_fingerprint_shape
    check (fingerprint ~ '^[A-F0-9]{64}$')
);

alter table public.couple_member_public_keys enable row level security;

revoke all on table public.couple_member_public_keys from public, anon, authenticated, service_role;
grant select, insert on table public.couple_member_public_keys to authenticated;

create policy couple_member_public_keys_select_active_members
  on public.couple_member_public_keys
  for select
  to authenticated
  using ((select private.is_active_couple_member(couple_id)));

create policy couple_member_public_keys_insert_own_active_membership
  on public.couple_member_public_keys
  for insert
  to authenticated
  with check (
    (select auth.uid()) = user_id
    and (select private.is_active_couple_member(couple_id))
  );

commit;

-- Validação obrigatória antes de aplicar:
-- * testar SELECT/INSERT/UPDATE com dois usuários de teste e um usuário sem vínculo;
-- * confirmar que o participante A não lê o cofre do participante B;
-- * confirmar que ambos leem as duas chaves públicas do próprio casal;
-- * confirmar que usuário externo não lê nem insere chave pública;
-- * confirmar que UPDATE de encrypted_private_key e DELETE são negados;
-- * confirmar que update de vault só afeta a própria linha;
-- * executar Supabase Security Advisors após a migração.

            and vault -> 'passwordEnvelope' ->> 'ciphertext' ~ '^[A-Za-z0-9_-]{64}

  constraint user_crypto_private_keys_envelope_shape check (
    jsonb_typeof(encrypted_private_key) = 'object'
    and jsonb_object_length(encrypted_private_key) = 4
    and encrypted_private_key ?& array['version', 'algorithm', 'iv', 'ciphertext']
    and encrypted_private_key ->> 'version' = '1'
    and encrypted_private_key ->> 'algorithm' = 'AES-GCM-256'
    and encrypted_private_key ->> 'iv' ~ '^[A-Za-z0-9_-]{16}$'
    and encrypted_private_key ->> 'ciphertext' ~ '^[A-Za-z0-9_-]{22,}$'
  )
);

alter table public.user_crypto_private_keys enable row level security;

revoke all on table public.user_crypto_private_keys from public, anon, authenticated, service_role;
grant select, insert on table public.user_crypto_private_keys to authenticated;
grant update (vault) on table public.user_crypto_private_keys to authenticated;

create policy user_crypto_private_keys_select_own
  on public.user_crypto_private_keys
  for select
  to authenticated
  using ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_insert_own
  on public.user_crypto_private_keys
  for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_update_own_vault
  on public.user_crypto_private_keys
  for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);


create table public.couple_member_public_keys (
  couple_id uuid not null,
  user_id uuid not null,
  key_version smallint not null default 1 check (key_version = 1),
  curve text not null default 'P-256' check (curve = 'P-256'),
  public_key jsonb not null,
  fingerprint char(64) not null,
  created_at timestamptz not null default now(),

  primary key (couple_id, user_id),
  constraint couple_member_public_keys_member_fk
    foreign key (couple_id, user_id)
    references public.couple_members(couple_id, user_id)
    on delete restrict,

  constraint couple_member_public_keys_jwk_shape check (
    jsonb_typeof(public_key) = 'object'
    and jsonb_object_length(public_key) = 4
    and public_key ?& array['kty', 'crv', 'x', 'y']
    and public_key ->> 'kty' = 'EC'
    and public_key ->> 'crv' = 'P-256'
    and public_key ->> 'x' ~ '^[A-Za-z0-9_-]{43}$'
    and public_key ->> 'y' ~ '^[A-Za-z0-9_-]{43}$'
  ),
  constraint couple_member_public_keys_fingerprint_shape
    check (fingerprint ~ '^[A-F0-9]{64}$')
);

alter table public.couple_member_public_keys enable row level security;

revoke all on table public.couple_member_public_keys from public, anon, authenticated, service_role;
grant select, insert on table public.couple_member_public_keys to authenticated;

create policy couple_member_public_keys_select_active_members
  on public.couple_member_public_keys
  for select
  to authenticated
  using ((select private.is_active_couple_member(couple_id)));

create policy couple_member_public_keys_insert_own_active_membership
  on public.couple_member_public_keys
  for insert
  to authenticated
  with check (
    (select auth.uid()) = user_id
    and (select private.is_active_couple_member(couple_id))
  );

commit;

-- Validação obrigatória antes de aplicar:
-- * testar SELECT/INSERT/UPDATE com dois usuários de teste e um usuário sem vínculo;
-- * confirmar que o participante A não lê o cofre do participante B;
-- * confirmar que ambos leem as duas chaves públicas do próprio casal;
-- * confirmar que usuário externo não lê nem insere chave pública;
-- * confirmar que UPDATE de encrypted_private_key e DELETE são negados;
-- * confirmar que update de vault só afeta a própria linha;
-- * executar Supabase Security Advisors após a migração.

        end
        and case
          when jsonb_typeof(vault -> 'recoveryEnvelope') <> 'object' then false
          else
            jsonb_object_length(vault -> 'recoveryEnvelope') = 7
            and (vault -> 'recoveryEnvelope') ?& array['version', 'algorithm', 'kdf', 'iterations', 'salt', 'iv', 'ciphertext']
            and vault -> 'recoveryEnvelope' ->> 'version' = '1'
            and vault -> 'recoveryEnvelope' ->> 'algorithm' = 'AES-GCM-256'
            and vault -> 'recoveryEnvelope' ->> 'kdf' = 'PBKDF2-SHA256'
            and vault -> 'recoveryEnvelope' ->> 'iterations' = '600000'
            and vault -> 'recoveryEnvelope' ->> 'salt' ~ '^[A-Za-z0-9_-]{22}

  constraint user_crypto_private_keys_envelope_shape check (
    jsonb_typeof(encrypted_private_key) = 'object'
    and jsonb_object_length(encrypted_private_key) = 4
    and encrypted_private_key ?& array['version', 'algorithm', 'iv', 'ciphertext']
    and encrypted_private_key ->> 'version' = '1'
    and encrypted_private_key ->> 'algorithm' = 'AES-GCM-256'
    and encrypted_private_key ->> 'iv' ~ '^[A-Za-z0-9_-]{16}$'
    and encrypted_private_key ->> 'ciphertext' ~ '^[A-Za-z0-9_-]{22,}$'
  )
);

alter table public.user_crypto_private_keys enable row level security;

revoke all on table public.user_crypto_private_keys from public, anon, authenticated, service_role;
grant select, insert on table public.user_crypto_private_keys to authenticated;
grant update (vault) on table public.user_crypto_private_keys to authenticated;

create policy user_crypto_private_keys_select_own
  on public.user_crypto_private_keys
  for select
  to authenticated
  using ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_insert_own
  on public.user_crypto_private_keys
  for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_update_own_vault
  on public.user_crypto_private_keys
  for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);


create table public.couple_member_public_keys (
  couple_id uuid not null,
  user_id uuid not null,
  key_version smallint not null default 1 check (key_version = 1),
  curve text not null default 'P-256' check (curve = 'P-256'),
  public_key jsonb not null,
  fingerprint char(64) not null,
  created_at timestamptz not null default now(),

  primary key (couple_id, user_id),
  constraint couple_member_public_keys_member_fk
    foreign key (couple_id, user_id)
    references public.couple_members(couple_id, user_id)
    on delete restrict,

  constraint couple_member_public_keys_jwk_shape check (
    jsonb_typeof(public_key) = 'object'
    and jsonb_object_length(public_key) = 4
    and public_key ?& array['kty', 'crv', 'x', 'y']
    and public_key ->> 'kty' = 'EC'
    and public_key ->> 'crv' = 'P-256'
    and public_key ->> 'x' ~ '^[A-Za-z0-9_-]{43}$'
    and public_key ->> 'y' ~ '^[A-Za-z0-9_-]{43}$'
  ),
  constraint couple_member_public_keys_fingerprint_shape
    check (fingerprint ~ '^[A-F0-9]{64}$')
);

alter table public.couple_member_public_keys enable row level security;

revoke all on table public.couple_member_public_keys from public, anon, authenticated, service_role;
grant select, insert on table public.couple_member_public_keys to authenticated;

create policy couple_member_public_keys_select_active_members
  on public.couple_member_public_keys
  for select
  to authenticated
  using ((select private.is_active_couple_member(couple_id)));

create policy couple_member_public_keys_insert_own_active_membership
  on public.couple_member_public_keys
  for insert
  to authenticated
  with check (
    (select auth.uid()) = user_id
    and (select private.is_active_couple_member(couple_id))
  );

commit;

-- Validação obrigatória antes de aplicar:
-- * testar SELECT/INSERT/UPDATE com dois usuários de teste e um usuário sem vínculo;
-- * confirmar que o participante A não lê o cofre do participante B;
-- * confirmar que ambos leem as duas chaves públicas do próprio casal;
-- * confirmar que usuário externo não lê nem insere chave pública;
-- * confirmar que UPDATE de encrypted_private_key e DELETE são negados;
-- * confirmar que update de vault só afeta a própria linha;
-- * executar Supabase Security Advisors após a migração.

            and vault -> 'recoveryEnvelope' ->> 'iv' ~ '^[A-Za-z0-9_-]{16}

  constraint user_crypto_private_keys_envelope_shape check (
    jsonb_typeof(encrypted_private_key) = 'object'
    and jsonb_object_length(encrypted_private_key) = 4
    and encrypted_private_key ?& array['version', 'algorithm', 'iv', 'ciphertext']
    and encrypted_private_key ->> 'version' = '1'
    and encrypted_private_key ->> 'algorithm' = 'AES-GCM-256'
    and encrypted_private_key ->> 'iv' ~ '^[A-Za-z0-9_-]{16}$'
    and encrypted_private_key ->> 'ciphertext' ~ '^[A-Za-z0-9_-]{22,}$'
  )
);

alter table public.user_crypto_private_keys enable row level security;

revoke all on table public.user_crypto_private_keys from public, anon, authenticated, service_role;
grant select, insert on table public.user_crypto_private_keys to authenticated;
grant update (vault) on table public.user_crypto_private_keys to authenticated;

create policy user_crypto_private_keys_select_own
  on public.user_crypto_private_keys
  for select
  to authenticated
  using ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_insert_own
  on public.user_crypto_private_keys
  for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_update_own_vault
  on public.user_crypto_private_keys
  for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);


create table public.couple_member_public_keys (
  couple_id uuid not null,
  user_id uuid not null,
  key_version smallint not null default 1 check (key_version = 1),
  curve text not null default 'P-256' check (curve = 'P-256'),
  public_key jsonb not null,
  fingerprint char(64) not null,
  created_at timestamptz not null default now(),

  primary key (couple_id, user_id),
  constraint couple_member_public_keys_member_fk
    foreign key (couple_id, user_id)
    references public.couple_members(couple_id, user_id)
    on delete restrict,

  constraint couple_member_public_keys_jwk_shape check (
    jsonb_typeof(public_key) = 'object'
    and jsonb_object_length(public_key) = 4
    and public_key ?& array['kty', 'crv', 'x', 'y']
    and public_key ->> 'kty' = 'EC'
    and public_key ->> 'crv' = 'P-256'
    and public_key ->> 'x' ~ '^[A-Za-z0-9_-]{43}$'
    and public_key ->> 'y' ~ '^[A-Za-z0-9_-]{43}$'
  ),
  constraint couple_member_public_keys_fingerprint_shape
    check (fingerprint ~ '^[A-F0-9]{64}$')
);

alter table public.couple_member_public_keys enable row level security;

revoke all on table public.couple_member_public_keys from public, anon, authenticated, service_role;
grant select, insert on table public.couple_member_public_keys to authenticated;

create policy couple_member_public_keys_select_active_members
  on public.couple_member_public_keys
  for select
  to authenticated
  using ((select private.is_active_couple_member(couple_id)));

create policy couple_member_public_keys_insert_own_active_membership
  on public.couple_member_public_keys
  for insert
  to authenticated
  with check (
    (select auth.uid()) = user_id
    and (select private.is_active_couple_member(couple_id))
  );

commit;

-- Validação obrigatória antes de aplicar:
-- * testar SELECT/INSERT/UPDATE com dois usuários de teste e um usuário sem vínculo;
-- * confirmar que o participante A não lê o cofre do participante B;
-- * confirmar que ambos leem as duas chaves públicas do próprio casal;
-- * confirmar que usuário externo não lê nem insere chave pública;
-- * confirmar que UPDATE de encrypted_private_key e DELETE são negados;
-- * confirmar que update de vault só afeta a própria linha;
-- * executar Supabase Security Advisors após a migração.

            and vault -> 'recoveryEnvelope' ->> 'ciphertext' ~ '^[A-Za-z0-9_-]{64}

  constraint user_crypto_private_keys_envelope_shape check (
    jsonb_typeof(encrypted_private_key) = 'object'
    and jsonb_object_length(encrypted_private_key) = 4
    and encrypted_private_key ?& array['version', 'algorithm', 'iv', 'ciphertext']
    and encrypted_private_key ->> 'version' = '1'
    and encrypted_private_key ->> 'algorithm' = 'AES-GCM-256'
    and encrypted_private_key ->> 'iv' ~ '^[A-Za-z0-9_-]{16}$'
    and encrypted_private_key ->> 'ciphertext' ~ '^[A-Za-z0-9_-]{22,}$'
  )
);

alter table public.user_crypto_private_keys enable row level security;

revoke all on table public.user_crypto_private_keys from public, anon, authenticated, service_role;
grant select, insert on table public.user_crypto_private_keys to authenticated;
grant update (vault) on table public.user_crypto_private_keys to authenticated;

create policy user_crypto_private_keys_select_own
  on public.user_crypto_private_keys
  for select
  to authenticated
  using ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_insert_own
  on public.user_crypto_private_keys
  for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_update_own_vault
  on public.user_crypto_private_keys
  for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);


create table public.couple_member_public_keys (
  couple_id uuid not null,
  user_id uuid not null,
  key_version smallint not null default 1 check (key_version = 1),
  curve text not null default 'P-256' check (curve = 'P-256'),
  public_key jsonb not null,
  fingerprint char(64) not null,
  created_at timestamptz not null default now(),

  primary key (couple_id, user_id),
  constraint couple_member_public_keys_member_fk
    foreign key (couple_id, user_id)
    references public.couple_members(couple_id, user_id)
    on delete restrict,

  constraint couple_member_public_keys_jwk_shape check (
    jsonb_typeof(public_key) = 'object'
    and jsonb_object_length(public_key) = 4
    and public_key ?& array['kty', 'crv', 'x', 'y']
    and public_key ->> 'kty' = 'EC'
    and public_key ->> 'crv' = 'P-256'
    and public_key ->> 'x' ~ '^[A-Za-z0-9_-]{43}$'
    and public_key ->> 'y' ~ '^[A-Za-z0-9_-]{43}$'
  ),
  constraint couple_member_public_keys_fingerprint_shape
    check (fingerprint ~ '^[A-F0-9]{64}$')
);

alter table public.couple_member_public_keys enable row level security;

revoke all on table public.couple_member_public_keys from public, anon, authenticated, service_role;
grant select, insert on table public.couple_member_public_keys to authenticated;

create policy couple_member_public_keys_select_active_members
  on public.couple_member_public_keys
  for select
  to authenticated
  using ((select private.is_active_couple_member(couple_id)));

create policy couple_member_public_keys_insert_own_active_membership
  on public.couple_member_public_keys
  for insert
  to authenticated
  with check (
    (select auth.uid()) = user_id
    and (select private.is_active_couple_member(couple_id))
  );

commit;

-- Validação obrigatória antes de aplicar:
-- * testar SELECT/INSERT/UPDATE com dois usuários de teste e um usuário sem vínculo;
-- * confirmar que o participante A não lê o cofre do participante B;
-- * confirmar que ambos leem as duas chaves públicas do próprio casal;
-- * confirmar que usuário externo não lê nem insere chave pública;
-- * confirmar que UPDATE de encrypted_private_key e DELETE são negados;
-- * confirmar que update de vault só afeta a própria linha;
-- * executar Supabase Security Advisors após a migração.

        end
    end
  ),

  constraint user_crypto_private_keys_envelope_shape check (
    jsonb_typeof(encrypted_private_key) = 'object'
    and jsonb_object_length(encrypted_private_key) = 4
    and encrypted_private_key ?& array['version', 'algorithm', 'iv', 'ciphertext']
    and encrypted_private_key ->> 'version' = '1'
    and encrypted_private_key ->> 'algorithm' = 'AES-GCM-256'
    and encrypted_private_key ->> 'iv' ~ '^[A-Za-z0-9_-]{16}$'
    and encrypted_private_key ->> 'ciphertext' ~ '^[A-Za-z0-9_-]{22,}$'
  )
);

alter table public.user_crypto_private_keys enable row level security;

revoke all on table public.user_crypto_private_keys from public, anon, authenticated, service_role;
grant select, insert on table public.user_crypto_private_keys to authenticated;
grant update (vault) on table public.user_crypto_private_keys to authenticated;

create policy user_crypto_private_keys_select_own
  on public.user_crypto_private_keys
  for select
  to authenticated
  using ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_insert_own
  on public.user_crypto_private_keys
  for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_update_own_vault
  on public.user_crypto_private_keys
  for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);


create table public.couple_member_public_keys (
  couple_id uuid not null,
  user_id uuid not null,
  key_version smallint not null default 1 check (key_version = 1),
  curve text not null default 'P-256' check (curve = 'P-256'),
  public_key jsonb not null,
  fingerprint char(64) not null,
  created_at timestamptz not null default now(),

  primary key (couple_id, user_id),
  constraint couple_member_public_keys_member_fk
    foreign key (couple_id, user_id)
    references public.couple_members(couple_id, user_id)
    on delete restrict,

  constraint couple_member_public_keys_jwk_shape check (
    jsonb_typeof(public_key) = 'object'
    and jsonb_object_length(public_key) = 4
    and public_key ?& array['kty', 'crv', 'x', 'y']
    and public_key ->> 'kty' = 'EC'
    and public_key ->> 'crv' = 'P-256'
    and public_key ->> 'x' ~ '^[A-Za-z0-9_-]{43}$'
    and public_key ->> 'y' ~ '^[A-Za-z0-9_-]{43}$'
  ),
  constraint couple_member_public_keys_fingerprint_shape
    check (fingerprint ~ '^[A-F0-9]{64}$')
);

alter table public.couple_member_public_keys enable row level security;

revoke all on table public.couple_member_public_keys from public, anon, authenticated, service_role;
grant select, insert on table public.couple_member_public_keys to authenticated;

create policy couple_member_public_keys_select_active_members
  on public.couple_member_public_keys
  for select
  to authenticated
  using ((select private.is_active_couple_member(couple_id)));

create policy couple_member_public_keys_insert_own_active_membership
  on public.couple_member_public_keys
  for insert
  to authenticated
  with check (
    (select auth.uid()) = user_id
    and (select private.is_active_couple_member(couple_id))
  );

commit;

-- Validação obrigatória antes de aplicar:
-- * testar SELECT/INSERT/UPDATE com dois usuários de teste e um usuário sem vínculo;
-- * confirmar que o participante A não lê o cofre do participante B;
-- * confirmar que ambos leem as duas chaves públicas do próprio casal;
-- * confirmar que usuário externo não lê nem insere chave pública;
-- * confirmar que UPDATE de encrypted_private_key e DELETE são negados;
-- * confirmar que update de vault só afeta a própria linha;
-- * executar Supabase Security Advisors após a migração.

    end
  )
);

alter table public.user_crypto_private_keys enable row level security;

revoke all on table public.user_crypto_private_keys from public, anon, authenticated, service_role;
grant select, insert on table public.user_crypto_private_keys to authenticated;
grant update (vault) on table public.user_crypto_private_keys to authenticated;

create policy user_crypto_private_keys_select_own
  on public.user_crypto_private_keys
  for select
  to authenticated
  using ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_insert_own
  on public.user_crypto_private_keys
  for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_update_own_vault
  on public.user_crypto_private_keys
  for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);


create table public.couple_member_public_keys (
  couple_id uuid not null,
  user_id uuid not null,
  key_version smallint not null default 1 check (key_version = 1),
  curve text not null default 'P-256' check (curve = 'P-256'),
  public_key jsonb not null,
  fingerprint char(64) not null,
  created_at timestamptz not null default now(),

  primary key (couple_id, user_id),
  constraint couple_member_public_keys_member_fk
    foreign key (couple_id, user_id)
    references public.couple_members(couple_id, user_id)
    on delete restrict,

  constraint couple_member_public_keys_jwk_shape check (
    jsonb_typeof(public_key) = 'object'
    and jsonb_object_length(public_key) = 4
    and public_key ?& array['kty', 'crv', 'x', 'y']
    and public_key ->> 'kty' = 'EC'
    and public_key ->> 'crv' = 'P-256'
    and public_key ->> 'x' ~ '^[A-Za-z0-9_-]{43}$'
    and public_key ->> 'y' ~ '^[A-Za-z0-9_-]{43}$'
  ),
  constraint couple_member_public_keys_fingerprint_shape
    check (fingerprint ~ '^[A-F0-9]{64}$')
);

alter table public.couple_member_public_keys enable row level security;

revoke all on table public.couple_member_public_keys from public, anon, authenticated, service_role;
grant select, insert on table public.couple_member_public_keys to authenticated;

create policy couple_member_public_keys_select_active_members
  on public.couple_member_public_keys
  for select
  to authenticated
  using ((select private.is_active_couple_member(couple_id)));

create policy couple_member_public_keys_insert_own_active_membership
  on public.couple_member_public_keys
  for insert
  to authenticated
  with check (
    (select auth.uid()) = user_id
    and (select private.is_active_couple_member(couple_id))
  );

commit;

-- Validação obrigatória antes de aplicar:
-- * testar SELECT/INSERT/UPDATE com dois usuários de teste e um usuário sem vínculo;
-- * confirmar que o participante A não lê o cofre do participante B;
-- * confirmar que ambos leem as duas chaves públicas do próprio casal;
-- * confirmar que usuário externo não lê nem insere chave pública;
-- * confirmar que UPDATE de encrypted_private_key e DELETE são negados;
-- * confirmar que update de vault só afeta a própria linha;
-- * executar Supabase Security Advisors após a migração.

            and vault -> 'passwordEnvelope' ->> 'iv' ~ '^[A-Za-z0-9_-]{16}

  constraint user_crypto_private_keys_envelope_shape check (
    jsonb_typeof(encrypted_private_key) = 'object'
    and jsonb_object_length(encrypted_private_key) = 4
    and encrypted_private_key ?& array['version', 'algorithm', 'iv', 'ciphertext']
    and encrypted_private_key ->> 'version' = '1'
    and encrypted_private_key ->> 'algorithm' = 'AES-GCM-256'
    and encrypted_private_key ->> 'iv' ~ '^[A-Za-z0-9_-]{16}$'
    and encrypted_private_key ->> 'ciphertext' ~ '^[A-Za-z0-9_-]{22,}$'
  )
);

alter table public.user_crypto_private_keys enable row level security;

revoke all on table public.user_crypto_private_keys from public, anon, authenticated, service_role;
grant select, insert on table public.user_crypto_private_keys to authenticated;
grant update (vault) on table public.user_crypto_private_keys to authenticated;

create policy user_crypto_private_keys_select_own
  on public.user_crypto_private_keys
  for select
  to authenticated
  using ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_insert_own
  on public.user_crypto_private_keys
  for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_update_own_vault
  on public.user_crypto_private_keys
  for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);


create table public.couple_member_public_keys (
  couple_id uuid not null,
  user_id uuid not null,
  key_version smallint not null default 1 check (key_version = 1),
  curve text not null default 'P-256' check (curve = 'P-256'),
  public_key jsonb not null,
  fingerprint char(64) not null,
  created_at timestamptz not null default now(),

  primary key (couple_id, user_id),
  constraint couple_member_public_keys_member_fk
    foreign key (couple_id, user_id)
    references public.couple_members(couple_id, user_id)
    on delete restrict,

  constraint couple_member_public_keys_jwk_shape check (
    jsonb_typeof(public_key) = 'object'
    and jsonb_object_length(public_key) = 4
    and public_key ?& array['kty', 'crv', 'x', 'y']
    and public_key ->> 'kty' = 'EC'
    and public_key ->> 'crv' = 'P-256'
    and public_key ->> 'x' ~ '^[A-Za-z0-9_-]{43}$'
    and public_key ->> 'y' ~ '^[A-Za-z0-9_-]{43}$'
  ),
  constraint couple_member_public_keys_fingerprint_shape
    check (fingerprint ~ '^[A-F0-9]{64}$')
);

alter table public.couple_member_public_keys enable row level security;

revoke all on table public.couple_member_public_keys from public, anon, authenticated, service_role;
grant select, insert on table public.couple_member_public_keys to authenticated;

create policy couple_member_public_keys_select_active_members
  on public.couple_member_public_keys
  for select
  to authenticated
  using ((select private.is_active_couple_member(couple_id)));

create policy couple_member_public_keys_insert_own_active_membership
  on public.couple_member_public_keys
  for insert
  to authenticated
  with check (
    (select auth.uid()) = user_id
    and (select private.is_active_couple_member(couple_id))
  );

commit;

-- Validação obrigatória antes de aplicar:
-- * testar SELECT/INSERT/UPDATE com dois usuários de teste e um usuário sem vínculo;
-- * confirmar que o participante A não lê o cofre do participante B;
-- * confirmar que ambos leem as duas chaves públicas do próprio casal;
-- * confirmar que usuário externo não lê nem insere chave pública;
-- * confirmar que UPDATE de encrypted_private_key e DELETE são negados;
-- * confirmar que update de vault só afeta a própria linha;
-- * executar Supabase Security Advisors após a migração.

            and vault -> 'passwordEnvelope' ->> 'ciphertext' ~ '^[A-Za-z0-9_-]{64}

  constraint user_crypto_private_keys_envelope_shape check (
    jsonb_typeof(encrypted_private_key) = 'object'
    and jsonb_object_length(encrypted_private_key) = 4
    and encrypted_private_key ?& array['version', 'algorithm', 'iv', 'ciphertext']
    and encrypted_private_key ->> 'version' = '1'
    and encrypted_private_key ->> 'algorithm' = 'AES-GCM-256'
    and encrypted_private_key ->> 'iv' ~ '^[A-Za-z0-9_-]{16}$'
    and encrypted_private_key ->> 'ciphertext' ~ '^[A-Za-z0-9_-]{22,}$'
  )
);

alter table public.user_crypto_private_keys enable row level security;

revoke all on table public.user_crypto_private_keys from public, anon, authenticated, service_role;
grant select, insert on table public.user_crypto_private_keys to authenticated;
grant update (vault) on table public.user_crypto_private_keys to authenticated;

create policy user_crypto_private_keys_select_own
  on public.user_crypto_private_keys
  for select
  to authenticated
  using ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_insert_own
  on public.user_crypto_private_keys
  for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_update_own_vault
  on public.user_crypto_private_keys
  for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);


create table public.couple_member_public_keys (
  couple_id uuid not null,
  user_id uuid not null,
  key_version smallint not null default 1 check (key_version = 1),
  curve text not null default 'P-256' check (curve = 'P-256'),
  public_key jsonb not null,
  fingerprint char(64) not null,
  created_at timestamptz not null default now(),

  primary key (couple_id, user_id),
  constraint couple_member_public_keys_member_fk
    foreign key (couple_id, user_id)
    references public.couple_members(couple_id, user_id)
    on delete restrict,

  constraint couple_member_public_keys_jwk_shape check (
    jsonb_typeof(public_key) = 'object'
    and jsonb_object_length(public_key) = 4
    and public_key ?& array['kty', 'crv', 'x', 'y']
    and public_key ->> 'kty' = 'EC'
    and public_key ->> 'crv' = 'P-256'
    and public_key ->> 'x' ~ '^[A-Za-z0-9_-]{43}$'
    and public_key ->> 'y' ~ '^[A-Za-z0-9_-]{43}$'
  ),
  constraint couple_member_public_keys_fingerprint_shape
    check (fingerprint ~ '^[A-F0-9]{64}$')
);

alter table public.couple_member_public_keys enable row level security;

revoke all on table public.couple_member_public_keys from public, anon, authenticated, service_role;
grant select, insert on table public.couple_member_public_keys to authenticated;

create policy couple_member_public_keys_select_active_members
  on public.couple_member_public_keys
  for select
  to authenticated
  using ((select private.is_active_couple_member(couple_id)));

create policy couple_member_public_keys_insert_own_active_membership
  on public.couple_member_public_keys
  for insert
  to authenticated
  with check (
    (select auth.uid()) = user_id
    and (select private.is_active_couple_member(couple_id))
  );

commit;

-- Validação obrigatória antes de aplicar:
-- * testar SELECT/INSERT/UPDATE com dois usuários de teste e um usuário sem vínculo;
-- * confirmar que o participante A não lê o cofre do participante B;
-- * confirmar que ambos leem as duas chaves públicas do próprio casal;
-- * confirmar que usuário externo não lê nem insere chave pública;
-- * confirmar que UPDATE de encrypted_private_key e DELETE são negados;
-- * confirmar que update de vault só afeta a própria linha;
-- * executar Supabase Security Advisors após a migração.

        end
        and case
          when jsonb_typeof(vault -> 'recoveryEnvelope') <> 'object' then false
          else
            jsonb_object_length(vault -> 'recoveryEnvelope') = 7
            and (vault -> 'recoveryEnvelope') ?& array['version', 'algorithm', 'kdf', 'iterations', 'salt', 'iv', 'ciphertext']
            and vault -> 'recoveryEnvelope' ->> 'version' = '1'
            and vault -> 'recoveryEnvelope' ->> 'algorithm' = 'AES-GCM-256'
            and vault -> 'recoveryEnvelope' ->> 'kdf' = 'PBKDF2-SHA256'
            and vault -> 'recoveryEnvelope' ->> 'iterations' = '600000'
            and vault -> 'recoveryEnvelope' ->> 'salt' ~ '^[A-Za-z0-9_-]{22}

  constraint user_crypto_private_keys_envelope_shape check (
    jsonb_typeof(encrypted_private_key) = 'object'
    and jsonb_object_length(encrypted_private_key) = 4
    and encrypted_private_key ?& array['version', 'algorithm', 'iv', 'ciphertext']
    and encrypted_private_key ->> 'version' = '1'
    and encrypted_private_key ->> 'algorithm' = 'AES-GCM-256'
    and encrypted_private_key ->> 'iv' ~ '^[A-Za-z0-9_-]{16}$'
    and encrypted_private_key ->> 'ciphertext' ~ '^[A-Za-z0-9_-]{22,}$'
  )
);

alter table public.user_crypto_private_keys enable row level security;

revoke all on table public.user_crypto_private_keys from public, anon, authenticated, service_role;
grant select, insert on table public.user_crypto_private_keys to authenticated;
grant update (vault) on table public.user_crypto_private_keys to authenticated;

create policy user_crypto_private_keys_select_own
  on public.user_crypto_private_keys
  for select
  to authenticated
  using ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_insert_own
  on public.user_crypto_private_keys
  for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_update_own_vault
  on public.user_crypto_private_keys
  for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);


create table public.couple_member_public_keys (
  couple_id uuid not null,
  user_id uuid not null,
  key_version smallint not null default 1 check (key_version = 1),
  curve text not null default 'P-256' check (curve = 'P-256'),
  public_key jsonb not null,
  fingerprint char(64) not null,
  created_at timestamptz not null default now(),

  primary key (couple_id, user_id),
  constraint couple_member_public_keys_member_fk
    foreign key (couple_id, user_id)
    references public.couple_members(couple_id, user_id)
    on delete restrict,

  constraint couple_member_public_keys_jwk_shape check (
    jsonb_typeof(public_key) = 'object'
    and jsonb_object_length(public_key) = 4
    and public_key ?& array['kty', 'crv', 'x', 'y']
    and public_key ->> 'kty' = 'EC'
    and public_key ->> 'crv' = 'P-256'
    and public_key ->> 'x' ~ '^[A-Za-z0-9_-]{43}$'
    and public_key ->> 'y' ~ '^[A-Za-z0-9_-]{43}$'
  ),
  constraint couple_member_public_keys_fingerprint_shape
    check (fingerprint ~ '^[A-F0-9]{64}$')
);

alter table public.couple_member_public_keys enable row level security;

revoke all on table public.couple_member_public_keys from public, anon, authenticated, service_role;
grant select, insert on table public.couple_member_public_keys to authenticated;

create policy couple_member_public_keys_select_active_members
  on public.couple_member_public_keys
  for select
  to authenticated
  using ((select private.is_active_couple_member(couple_id)));

create policy couple_member_public_keys_insert_own_active_membership
  on public.couple_member_public_keys
  for insert
  to authenticated
  with check (
    (select auth.uid()) = user_id
    and (select private.is_active_couple_member(couple_id))
  );

commit;

-- Validação obrigatória antes de aplicar:
-- * testar SELECT/INSERT/UPDATE com dois usuários de teste e um usuário sem vínculo;
-- * confirmar que o participante A não lê o cofre do participante B;
-- * confirmar que ambos leem as duas chaves públicas do próprio casal;
-- * confirmar que usuário externo não lê nem insere chave pública;
-- * confirmar que UPDATE de encrypted_private_key e DELETE são negados;
-- * confirmar que update de vault só afeta a própria linha;
-- * executar Supabase Security Advisors após a migração.

            and vault -> 'recoveryEnvelope' ->> 'iv' ~ '^[A-Za-z0-9_-]{16}

  constraint user_crypto_private_keys_envelope_shape check (
    jsonb_typeof(encrypted_private_key) = 'object'
    and jsonb_object_length(encrypted_private_key) = 4
    and encrypted_private_key ?& array['version', 'algorithm', 'iv', 'ciphertext']
    and encrypted_private_key ->> 'version' = '1'
    and encrypted_private_key ->> 'algorithm' = 'AES-GCM-256'
    and encrypted_private_key ->> 'iv' ~ '^[A-Za-z0-9_-]{16}$'
    and encrypted_private_key ->> 'ciphertext' ~ '^[A-Za-z0-9_-]{22,}$'
  )
);

alter table public.user_crypto_private_keys enable row level security;

revoke all on table public.user_crypto_private_keys from public, anon, authenticated, service_role;
grant select, insert on table public.user_crypto_private_keys to authenticated;
grant update (vault) on table public.user_crypto_private_keys to authenticated;

create policy user_crypto_private_keys_select_own
  on public.user_crypto_private_keys
  for select
  to authenticated
  using ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_insert_own
  on public.user_crypto_private_keys
  for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_update_own_vault
  on public.user_crypto_private_keys
  for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);


create table public.couple_member_public_keys (
  couple_id uuid not null,
  user_id uuid not null,
  key_version smallint not null default 1 check (key_version = 1),
  curve text not null default 'P-256' check (curve = 'P-256'),
  public_key jsonb not null,
  fingerprint char(64) not null,
  created_at timestamptz not null default now(),

  primary key (couple_id, user_id),
  constraint couple_member_public_keys_member_fk
    foreign key (couple_id, user_id)
    references public.couple_members(couple_id, user_id)
    on delete restrict,

  constraint couple_member_public_keys_jwk_shape check (
    jsonb_typeof(public_key) = 'object'
    and jsonb_object_length(public_key) = 4
    and public_key ?& array['kty', 'crv', 'x', 'y']
    and public_key ->> 'kty' = 'EC'
    and public_key ->> 'crv' = 'P-256'
    and public_key ->> 'x' ~ '^[A-Za-z0-9_-]{43}$'
    and public_key ->> 'y' ~ '^[A-Za-z0-9_-]{43}$'
  ),
  constraint couple_member_public_keys_fingerprint_shape
    check (fingerprint ~ '^[A-F0-9]{64}$')
);

alter table public.couple_member_public_keys enable row level security;

revoke all on table public.couple_member_public_keys from public, anon, authenticated, service_role;
grant select, insert on table public.couple_member_public_keys to authenticated;

create policy couple_member_public_keys_select_active_members
  on public.couple_member_public_keys
  for select
  to authenticated
  using ((select private.is_active_couple_member(couple_id)));

create policy couple_member_public_keys_insert_own_active_membership
  on public.couple_member_public_keys
  for insert
  to authenticated
  with check (
    (select auth.uid()) = user_id
    and (select private.is_active_couple_member(couple_id))
  );

commit;

-- Validação obrigatória antes de aplicar:
-- * testar SELECT/INSERT/UPDATE com dois usuários de teste e um usuário sem vínculo;
-- * confirmar que o participante A não lê o cofre do participante B;
-- * confirmar que ambos leem as duas chaves públicas do próprio casal;
-- * confirmar que usuário externo não lê nem insere chave pública;
-- * confirmar que UPDATE de encrypted_private_key e DELETE são negados;
-- * confirmar que update de vault só afeta a própria linha;
-- * executar Supabase Security Advisors após a migração.

            and vault -> 'recoveryEnvelope' ->> 'ciphertext' ~ '^[A-Za-z0-9_-]{64}

  constraint user_crypto_private_keys_envelope_shape check (
    jsonb_typeof(encrypted_private_key) = 'object'
    and jsonb_object_length(encrypted_private_key) = 4
    and encrypted_private_key ?& array['version', 'algorithm', 'iv', 'ciphertext']
    and encrypted_private_key ->> 'version' = '1'
    and encrypted_private_key ->> 'algorithm' = 'AES-GCM-256'
    and encrypted_private_key ->> 'iv' ~ '^[A-Za-z0-9_-]{16}$'
    and encrypted_private_key ->> 'ciphertext' ~ '^[A-Za-z0-9_-]{22,}$'
  )
);

alter table public.user_crypto_private_keys enable row level security;

revoke all on table public.user_crypto_private_keys from public, anon, authenticated, service_role;
grant select, insert on table public.user_crypto_private_keys to authenticated;
grant update (vault) on table public.user_crypto_private_keys to authenticated;

create policy user_crypto_private_keys_select_own
  on public.user_crypto_private_keys
  for select
  to authenticated
  using ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_insert_own
  on public.user_crypto_private_keys
  for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_update_own_vault
  on public.user_crypto_private_keys
  for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);


create table public.couple_member_public_keys (
  couple_id uuid not null,
  user_id uuid not null,
  key_version smallint not null default 1 check (key_version = 1),
  curve text not null default 'P-256' check (curve = 'P-256'),
  public_key jsonb not null,
  fingerprint char(64) not null,
  created_at timestamptz not null default now(),

  primary key (couple_id, user_id),
  constraint couple_member_public_keys_member_fk
    foreign key (couple_id, user_id)
    references public.couple_members(couple_id, user_id)
    on delete restrict,

  constraint couple_member_public_keys_jwk_shape check (
    jsonb_typeof(public_key) = 'object'
    and jsonb_object_length(public_key) = 4
    and public_key ?& array['kty', 'crv', 'x', 'y']
    and public_key ->> 'kty' = 'EC'
    and public_key ->> 'crv' = 'P-256'
    and public_key ->> 'x' ~ '^[A-Za-z0-9_-]{43}$'
    and public_key ->> 'y' ~ '^[A-Za-z0-9_-]{43}$'
  ),
  constraint couple_member_public_keys_fingerprint_shape
    check (fingerprint ~ '^[A-F0-9]{64}$')
);

alter table public.couple_member_public_keys enable row level security;

revoke all on table public.couple_member_public_keys from public, anon, authenticated, service_role;
grant select, insert on table public.couple_member_public_keys to authenticated;

create policy couple_member_public_keys_select_active_members
  on public.couple_member_public_keys
  for select
  to authenticated
  using ((select private.is_active_couple_member(couple_id)));

create policy couple_member_public_keys_insert_own_active_membership
  on public.couple_member_public_keys
  for insert
  to authenticated
  with check (
    (select auth.uid()) = user_id
    and (select private.is_active_couple_member(couple_id))
  );

commit;

-- Validação obrigatória antes de aplicar:
-- * testar SELECT/INSERT/UPDATE com dois usuários de teste e um usuário sem vínculo;
-- * confirmar que o participante A não lê o cofre do participante B;
-- * confirmar que ambos leem as duas chaves públicas do próprio casal;
-- * confirmar que usuário externo não lê nem insere chave pública;
-- * confirmar que UPDATE de encrypted_private_key e DELETE são negados;
-- * confirmar que update de vault só afeta a própria linha;
-- * executar Supabase Security Advisors após a migração.

        end
    end
  ),

  constraint user_crypto_private_keys_envelope_shape check (
    jsonb_typeof(encrypted_private_key) = 'object'
    and jsonb_object_length(encrypted_private_key) = 4
    and encrypted_private_key ?& array['version', 'algorithm', 'iv', 'ciphertext']
    and encrypted_private_key ->> 'version' = '1'
    and encrypted_private_key ->> 'algorithm' = 'AES-GCM-256'
    and encrypted_private_key ->> 'iv' ~ '^[A-Za-z0-9_-]{16}$'
    and encrypted_private_key ->> 'ciphertext' ~ '^[A-Za-z0-9_-]{22,}$'
  )
);

alter table public.user_crypto_private_keys enable row level security;

revoke all on table public.user_crypto_private_keys from public, anon, authenticated, service_role;
grant select, insert on table public.user_crypto_private_keys to authenticated;
grant update (vault) on table public.user_crypto_private_keys to authenticated;

create policy user_crypto_private_keys_select_own
  on public.user_crypto_private_keys
  for select
  to authenticated
  using ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_insert_own
  on public.user_crypto_private_keys
  for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

create policy user_crypto_private_keys_update_own_vault
  on public.user_crypto_private_keys
  for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);


create table public.couple_member_public_keys (
  couple_id uuid not null,
  user_id uuid not null,
  key_version smallint not null default 1 check (key_version = 1),
  curve text not null default 'P-256' check (curve = 'P-256'),
  public_key jsonb not null,
  fingerprint char(64) not null,
  created_at timestamptz not null default now(),

  primary key (couple_id, user_id),
  constraint couple_member_public_keys_member_fk
    foreign key (couple_id, user_id)
    references public.couple_members(couple_id, user_id)
    on delete restrict,

  constraint couple_member_public_keys_jwk_shape check (
    jsonb_typeof(public_key) = 'object'
    and jsonb_object_length(public_key) = 4
    and public_key ?& array['kty', 'crv', 'x', 'y']
    and public_key ->> 'kty' = 'EC'
    and public_key ->> 'crv' = 'P-256'
    and public_key ->> 'x' ~ '^[A-Za-z0-9_-]{43}$'
    and public_key ->> 'y' ~ '^[A-Za-z0-9_-]{43}$'
  ),
  constraint couple_member_public_keys_fingerprint_shape
    check (fingerprint ~ '^[A-F0-9]{64}$')
);

alter table public.couple_member_public_keys enable row level security;

revoke all on table public.couple_member_public_keys from public, anon, authenticated, service_role;
grant select, insert on table public.couple_member_public_keys to authenticated;

create policy couple_member_public_keys_select_active_members
  on public.couple_member_public_keys
  for select
  to authenticated
  using ((select private.is_active_couple_member(couple_id)));

create policy couple_member_public_keys_insert_own_active_membership
  on public.couple_member_public_keys
  for insert
  to authenticated
  with check (
    (select auth.uid()) = user_id
    and (select private.is_active_couple_member(couple_id))
  );

commit;

-- Validação obrigatória antes de aplicar:
-- * testar SELECT/INSERT/UPDATE com dois usuários de teste e um usuário sem vínculo;
-- * confirmar que o participante A não lê o cofre do participante B;
-- * confirmar que ambos leem as duas chaves públicas do próprio casal;
-- * confirmar que usuário externo não lê nem insere chave pública;
-- * confirmar que UPDATE de encrypted_private_key e DELETE são negados;
-- * confirmar que update de vault só afeta a própria linha;
-- * executar Supabase Security Advisors após a migração.

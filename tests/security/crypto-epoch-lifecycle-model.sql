-- MODELO DE TESTE, NAO E MIGRACAO.
-- Simula apenas as invariantes transacionais do ciclo de épocas criptográficas.
-- Não implementa criptografia real, RLS, nem substitui testes contra o schema Supabase.

\set ON_ERROR_STOP on
create schema lifecycle_model;

create table lifecycle_model.couples (
  id uuid primary key,
  current_epoch integer,
  crypto_state text not null default 'rotation_required'
    check (crypto_state in ('active','rotation_required'))
);

create table lifecycle_model.members (
  couple_id uuid not null references lifecycle_model.couples(id),
  user_id uuid not null,
  revoked_at timestamptz,
  primary key (couple_id,user_id)
);

create table lifecycle_model.epochs (
  couple_id uuid not null references lifecycle_model.couples(id),
  epoch integer not null check (epoch > 0),
  status text not null check (status in ('pending','active','rotation_required','retired')),
  created_at timestamptz not null default now(),
  primary key (couple_id,epoch)
);

create table lifecycle_model.member_keys (
  couple_id uuid not null,
  epoch integer not null,
  user_id uuid not null,
  fingerprint text not null check (fingerprint ~ '^[A-F0-9]{64}$'),
  primary key (couple_id,epoch,user_id),
  foreign key (couple_id,epoch)
    references lifecycle_model.epochs(couple_id,epoch),
  foreign key (couple_id,user_id)
    references lifecycle_model.members(couple_id,user_id)
);

create table lifecycle_model.records (
  id uuid primary key,
  couple_id uuid not null references lifecycle_model.couples(id),
  crypto_epoch integer not null,
  ciphertext text not null,
  foreign key (couple_id,crypto_epoch)
    references lifecycle_model.epochs(couple_id,epoch)
);

create function lifecycle_model.leave_member(p_couple uuid,p_user uuid)
returns void language plpgsql as $$
begin
  update lifecycle_model.members
     set revoked_at = now()
   where couple_id=p_couple and user_id=p_user and revoked_at is null;
  if not found then raise exception 'member_not_active'; end if;

  update lifecycle_model.epochs
     set status='rotation_required'
   where couple_id=p_couple and status='active';

  update lifecycle_model.couples
     set crypto_state='rotation_required'
   where id=p_couple;
end $$;

create function lifecycle_model.rejoin_member(p_couple uuid,p_user uuid)
returns void language plpgsql as $$
begin
  update lifecycle_model.members
     set revoked_at=null
   where couple_id=p_couple and user_id=p_user and revoked_at is not null;
  if not found then raise exception 'historical_member_not_found'; end if;

  update lifecycle_model.couples
     set crypto_state='rotation_required'
   where id=p_couple;
end $$;

create function lifecycle_model.begin_epoch(p_couple uuid,p_epoch integer)
returns void language plpgsql as $$
declare v_current integer;
begin
  select current_epoch into v_current
    from lifecycle_model.couples where id=p_couple for update;
  if not found then raise exception 'couple_not_found'; end if;
  if exists(select 1 from lifecycle_model.epochs
             where couple_id=p_couple and epoch>=p_epoch) then
    raise exception 'epoch_must_increase';
  end if;
  if exists(select 1 from lifecycle_model.epochs
             where couple_id=p_couple and status='pending') then
    raise exception 'pending_epoch_exists';
  end if;
  insert into lifecycle_model.epochs(couple_id,epoch,status)
  values(p_couple,p_epoch,'pending');
  update lifecycle_model.couples set crypto_state='rotation_required'
   where id=p_couple;
end $$;

create function lifecycle_model.register_member_key(
  p_couple uuid,p_epoch integer,p_user uuid,p_fingerprint text
) returns void language plpgsql as $$
begin
  if not exists(select 1 from lifecycle_model.members
    where couple_id=p_couple and user_id=p_user and revoked_at is null) then
    raise exception 'member_not_active';
  end if;
  if not exists(select 1 from lifecycle_model.epochs
    where couple_id=p_couple and epoch=p_epoch and status='pending') then
    raise exception 'epoch_not_pending';
  end if;
  if exists(select 1 from lifecycle_model.member_keys
    where couple_id=p_couple and user_id=p_user and fingerprint=p_fingerprint) then
    raise exception 'public_key_must_rotate';
  end if;
  insert into lifecycle_model.member_keys(couple_id,epoch,user_id,fingerprint)
  values(p_couple,p_epoch,p_user,p_fingerprint);
end $$;

create function lifecycle_model.reencrypt_history(p_couple uuid,p_epoch integer)
returns void language plpgsql as $$
begin
  if not exists(select 1 from lifecycle_model.epochs
    where couple_id=p_couple and epoch=p_epoch and status='pending') then
    raise exception 'epoch_not_pending';
  end if;
  -- Simula a substituição por ciphertexts gerados pelos clientes.
  -- Não executa AES nem valida conteúdo criptográfico.
  update lifecycle_model.records
     set crypto_epoch=p_epoch,
         ciphertext='client-produced-ciphertext-for-epoch-'||p_epoch
   where couple_id=p_couple and crypto_epoch<>p_epoch;
end $$;

create function lifecycle_model.activate_epoch(p_couple uuid,p_epoch integer)
returns void language plpgsql as $$
declare v_active_count integer; v_key_count integer;
begin
  perform 1 from lifecycle_model.couples where id=p_couple for update;
  if not found then raise exception 'couple_not_found'; end if;

  if not exists(select 1 from lifecycle_model.epochs
    where couple_id=p_couple and epoch=p_epoch and status='pending') then
    raise exception 'epoch_not_pending';
  end if;

  select count(*) into v_active_count
    from lifecycle_model.members
   where couple_id=p_couple and revoked_at is null;
  select count(*) into v_key_count
    from lifecycle_model.member_keys k
    join lifecycle_model.members m
      on m.couple_id=k.couple_id and m.user_id=k.user_id
   where k.couple_id=p_couple and k.epoch=p_epoch and m.revoked_at is null;

  if v_active_count=0 or v_key_count<>v_active_count then
    raise exception 'missing_active_member_key';
  end if;

  if exists(select 1 from lifecycle_model.records
    where couple_id=p_couple and crypto_epoch<>p_epoch) then
    raise exception 'history_not_reencrypted';
  end if;

  update lifecycle_model.epochs
     set status='retired'
   where couple_id=p_couple and status in ('active','rotation_required');
  update lifecycle_model.epochs
     set status='active'
   where couple_id=p_couple and epoch=p_epoch;

  update lifecycle_model.couples
     set current_epoch=p_epoch,crypto_state='active'
   where id=p_couple;
end $$;

create function lifecycle_model.write_record(
  p_id uuid,p_couple uuid,p_epoch integer,p_ciphertext text
) returns void language plpgsql as $$
begin
  if not exists(select 1 from lifecycle_model.couples
    where id=p_couple and current_epoch=p_epoch and crypto_state='active') then
    raise exception 'writes_blocked_until_epoch_active';
  end if;
  if not exists(select 1 from lifecycle_model.epochs
    where couple_id=p_couple and epoch=p_epoch and status='active') then
    raise exception 'epoch_not_active';
  end if;
  insert into lifecycle_model.records(id,couple_id,crypto_epoch,ciphertext)
  values(p_id,p_couple,p_epoch,p_ciphertext);
end $$;

create function lifecycle_model.can_read_epoch_key(
  p_couple uuid,p_epoch integer,p_user uuid
) returns boolean language sql stable as $$
  select exists(
    select 1
      from lifecycle_model.members m
      join lifecycle_model.epochs e on e.couple_id=m.couple_id
     where m.couple_id=p_couple and m.user_id=p_user
       and m.revoked_at is null
       and e.epoch=p_epoch and e.status='active'
       and exists(select 1 from lifecycle_model.member_keys k
         where k.couple_id=p_couple and k.epoch=p_epoch and k.user_id=p_user)
  )
$$;

-- Fixture: duas identidades, um casal e uma época inicial.
insert into lifecycle_model.couples(id)
values('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa');
insert into lifecycle_model.members(couple_id,user_id) values
 ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','11111111-1111-4111-8111-111111111111'),
 ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','22222222-2222-4222-8222-222222222222');

select lifecycle_model.begin_epoch('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',1);
select lifecycle_model.register_member_key('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',1,'11111111-1111-4111-8111-111111111111',repeat('A',64));
select lifecycle_model.register_member_key('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',1,'22222222-2222-4222-8222-222222222222',repeat('B',64));
select lifecycle_model.activate_epoch('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',1);
select lifecycle_model.write_record('aaaaaaaa-0000-4000-8000-000000000001','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',1,'ciphertext-v1');

-- Saída: época anterior perde o estado ativo e todas as novas gravações são bloqueadas.
select lifecycle_model.leave_member('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','22222222-2222-4222-8222-222222222222');
do $$ begin
  if lifecycle_model.can_read_epoch_key('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',1,'22222222-2222-4222-8222-222222222222') then
    raise exception 'revoked_member_still_reads_active_key';
  end if;
  begin
    perform lifecycle_model.write_record('aaaaaaaa-0000-4000-8000-000000000002','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',1,'must-fail');
    raise exception 'old_epoch_write_was_allowed';
  exception when others then
    if sqlerrm='old_epoch_write_was_allowed' then raise; end if;
    if sqlerrm<>'writes_blocked_until_epoch_active' then raise; end if;
  end;
end $$;

-- Época solo para o participante restante: histórico precisa ser recriptografado antes da ativação.
select lifecycle_model.begin_epoch('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',2);
select lifecycle_model.register_member_key('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',2,'11111111-1111-4111-8111-111111111111',repeat('C',64));
select lifecycle_model.reencrypt_history('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',2);
select lifecycle_model.activate_epoch('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',2);
select lifecycle_model.write_record('aaaaaaaa-0000-4000-8000-000000000003','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',2,'ciphertext-v2');

-- Reentrada da mesma identidade: precisa de uma época maior e uma chave nova para cada membro.
select lifecycle_model.rejoin_member('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','22222222-2222-4222-8222-222222222222');
select lifecycle_model.begin_epoch('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',3);
select lifecycle_model.register_member_key('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',3,'11111111-1111-4111-8111-111111111111',repeat('D',64));
select lifecycle_model.register_member_key('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',3,'22222222-2222-4222-8222-222222222222',repeat('E',64));

-- A chave antiga da identidade que retornou não pode ser reutilizada na nova época.
do $$ begin
  if exists(
    select 1 from lifecycle_model.member_keys oldk
    join lifecycle_model.member_keys newk
      on newk.couple_id=oldk.couple_id and newk.user_id=oldk.user_id
    where oldk.couple_id='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'
      and oldk.epoch=1 and newk.epoch=3
      and oldk.fingerprint=newk.fingerprint
  ) then raise exception 'rejoined_member_reused_old_public_key'; end if;
end $$;

select lifecycle_model.reencrypt_history('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',3);
select lifecycle_model.activate_epoch('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',3);

do $$ begin
  if not lifecycle_model.can_read_epoch_key('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',3,'11111111-1111-4111-8111-111111111111') then
    raise exception 'remaining_member_cannot_read_new_epoch';
  end if;
  if not lifecycle_model.can_read_epoch_key('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',3,'22222222-2222-4222-8222-222222222222') then
    raise exception 'rejoined_member_cannot_read_new_epoch';
  end if;
  if exists(select 1 from lifecycle_model.records
    where couple_id='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa' and crypto_epoch<>3) then
    raise exception 'old_ciphertext_remains_after_reencryption';
  end if;
  if (select status from lifecycle_model.epochs
      where couple_id='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa' and epoch=1) <> 'retired' then
    raise exception 'old_epoch_not_retired';
  end if;
  if (select current_epoch from lifecycle_model.couples
      where id='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa') <> 3 then
    raise exception 'current_epoch_not_advanced';
  end if;
end $$;

-- Uma identidade externa nunca consegue obter acesso por não ter associação ativa/chave.
do $$ begin
  if lifecycle_model.can_read_epoch_key('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',3,'33333333-3333-4333-8333-333333333333') then
    raise exception 'outsider_can_read_new_epoch';
  end if;
end $$;

select 'Modelo de ciclo de épocas aprovado: saída, bloqueio, rotação solo, reentrada, nova chave, recriptografia histórica e ativação.' as resultado;

-- MODELO DE TESTE DESCARTAVEL. NAO E MIGRACAO E NAO E O SCHEMA REAL.
-- Reproduz invariantes das funcoes atuais leave_couple/review_couple_invite_request
-- e acrescenta o estado criptografico necessario. Nao implementa AES, RLS ou concorrencia real.
\set ON_ERROR_STOP on
create schema crypto_flow_model;

create table crypto_flow_model.couples(
 id uuid primary key,
 status text not null default 'active' check(status in ('active','closed')),
 current_epoch integer,
 crypto_state text not null default 'active' check(crypto_state in ('active','rotation_required','join_pending'))
);
create table crypto_flow_model.members(
 couple_id uuid not null references crypto_flow_model.couples(id),
 user_id uuid not null,
 slot smallint not null check(slot in (1,2)),
 member_role text not null check(member_role in ('owner','member')),
 joined_at timestamptz not null default now(),
 revoked_at timestamptz,
 crypto_join_state text not null default 'ready' check(crypto_join_state in ('ready','pending')),
 primary key(couple_id,user_id),
 unique(couple_id,slot) deferrable initially deferred
);
create table crypto_flow_model.epochs(
 couple_id uuid not null references crypto_flow_model.couples(id),
 epoch integer not null check(epoch>0),
 status text not null check(status in ('pending','active','rotation_required','retired')),
 primary key(couple_id,epoch)
);
create table crypto_flow_model.member_envelopes(
 couple_id uuid not null,
 epoch integer not null,
 user_id uuid not null,
 public_fingerprint text not null check(public_fingerprint ~ '^[A-F0-9]{64}$'),
 dek_envelope text not null check(length(dek_envelope)>20),
 fingerprint_confirmed boolean not null default false,
 primary key(couple_id,epoch,user_id),
 foreign key(couple_id,epoch) references crypto_flow_model.epochs(couple_id,epoch),
 foreign key(couple_id,user_id) references crypto_flow_model.members(couple_id,user_id)
);
create table crypto_flow_model.records(
 id uuid primary key,
 couple_id uuid not null references crypto_flow_model.couples(id),
 epoch integer not null,
 record_type text not null default 'opaque',
 record_key uuid not null,
 envelope jsonb not null,
 foreign key(couple_id,epoch) references crypto_flow_model.epochs(couple_id,epoch)
);
create table crypto_flow_model.invites(
 id uuid primary key,
 couple_id uuid not null references crypto_flow_model.couples(id),
 created_by uuid not null,
 expires_at timestamptz not null,
 consumed_at timestamptz,
 canceled_at timestamptz
);
create table crypto_flow_model.invite_requests(
 id uuid primary key,
 invite_id uuid not null references crypto_flow_model.invites(id),
 requester_id uuid not null,
 status text not null default 'pending' check(status in ('pending','approved','rejected'))
);
create table crypto_flow_model.quiz_answers(
 quiz_id uuid primary key,
 couple_id uuid not null,
 responder_id uuid not null,
 creator_id uuid not null,
 epoch integer not null,
 answer_envelope text not null,
 creator_envelope text,
 shared_at timestamptz,
 foreign key(couple_id,epoch) references crypto_flow_model.epochs(couple_id,epoch),
 check((shared_at is null and creator_envelope is null) or
       (shared_at is not null and creator_envelope is not null))
);

create function crypto_flow_model.leave_couple(p_couple uuid,p_actor uuid)
returns void language plpgsql as $$
declare v_member crypto_flow_model.members%rowtype; v_other crypto_flow_model.members%rowtype;
begin
 select * into v_member from crypto_flow_model.members
  where couple_id=p_couple and user_id=p_actor and revoked_at is null;
 if not found then raise exception 'not_linked'; end if;
 perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_couple::text,0));
 perform 1 from crypto_flow_model.couples where id=p_couple and status='active' for update;
 if not found then raise exception 'couple_unavailable'; end if;
 select * into v_member from crypto_flow_model.members
  where couple_id=p_couple and user_id=p_actor and revoked_at is null for update;
 if not found then raise exception 'not_linked'; end if;
 select * into v_other from crypto_flow_model.members
  where couple_id=p_couple and user_id<>p_actor and revoked_at is null for update;
 if not found then raise exception 'last_member_cannot_leave'; end if;

 update crypto_flow_model.members set revoked_at=now(),crypto_join_state='pending'
  where couple_id=p_couple and user_id=p_actor;
 update crypto_flow_model.epochs set status='rotation_required'
  where couple_id=p_couple and status='active';
 update crypto_flow_model.couples set crypto_state='rotation_required'
  where id=p_couple;
 if v_member.slot=1 then
  update crypto_flow_model.members set slot=1,member_role='owner'
   where couple_id=p_couple and user_id=v_other.user_id and revoked_at is null;
  -- slot 2 remains available for a later rejoin
  update crypto_flow_model.members set slot=2,member_role='member'
   where couple_id=p_couple and user_id=p_actor;
 end if;
end $$;

create function crypto_flow_model.review_invite(p_request uuid,p_actor uuid,p_approve boolean)
returns void language plpgsql as $$
declare v_req crypto_flow_model.invite_requests%rowtype; v_inv crypto_flow_model.invites%rowtype;
 v_member_count integer; v_old_revoked timestamptz;
begin
 select * into v_req from crypto_flow_model.invite_requests where id=p_request;
 if not found then raise exception 'request_unavailable'; end if;
 select * into v_inv from crypto_flow_model.invites where id=v_req.invite_id for update;
 if not found then raise exception 'invite_unavailable'; end if;
 select * into v_req from crypto_flow_model.invite_requests where id=p_request for update;
 if not found or v_req.status<>'pending' then raise exception 'request_unavailable'; end if;
 perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(v_inv.couple_id::text,0));
 perform 1 from crypto_flow_model.couples where id=v_inv.couple_id and status='active' for update;
 if not found then raise exception 'couple_unavailable'; end if;
 if not exists(select 1 from crypto_flow_model.members
   where couple_id=v_inv.couple_id and user_id=p_actor and slot=1
    and member_role='owner' and revoked_at is null)
   or v_inv.created_by<>p_actor then raise exception 'not_authorized'; end if;
 if not p_approve then
  update crypto_flow_model.invite_requests set status='rejected' where id=p_request;
  return;
 end if;
 if v_inv.expires_at<=now() or v_inv.consumed_at is not null or v_inv.canceled_at is not null
   or v_req.requester_id=p_actor then raise exception 'invite_unavailable'; end if;
 if exists(select 1 from crypto_flow_model.members
   where user_id=v_req.requester_id and revoked_at is null) then
   raise exception 'requester_already_linked';
 end if;
 select count(*) into v_member_count from crypto_flow_model.members
  where couple_id=v_inv.couple_id and revoked_at is null;
 if v_member_count>=2 then raise exception 'couple_full'; end if;

 insert into crypto_flow_model.members(couple_id,user_id,slot,member_role,crypto_join_state)
 values(v_inv.couple_id,v_req.requester_id,2,'member','pending')
 on conflict(couple_id,user_id) do update
  set slot=2,member_role='member',joined_at=now(),revoked_at=null,crypto_join_state='pending';

 update crypto_flow_model.epochs set status='rotation_required'
  where couple_id=v_inv.couple_id and status='active';
 update crypto_flow_model.couples set crypto_state='join_pending'
  where id=v_inv.couple_id;
 update crypto_flow_model.invites set consumed_at=now() where id=v_inv.id;
 update crypto_flow_model.invite_requests set status='approved' where id=p_request;
end $$;

create function crypto_flow_model.begin_epoch(p_couple uuid,p_epoch integer)
returns void language plpgsql as $$
begin
 perform 1 from crypto_flow_model.couples where id=p_couple for update;
 if not found then raise exception 'couple_not_found'; end if;
 if exists(select 1 from crypto_flow_model.epochs where couple_id=p_couple and epoch>=p_epoch)
 then raise exception 'epoch_must_increase'; end if;
 if exists(select 1 from crypto_flow_model.epochs where couple_id=p_couple and status='pending')
 then raise exception 'pending_epoch_exists'; end if;
 insert into crypto_flow_model.epochs values(p_couple,p_epoch,'pending');
 update crypto_flow_model.couples set crypto_state='rotation_required' where id=p_couple;
end $$;

-- p_actor representa auth.uid() no modelo descartável. A identidade que
-- cadastra a chave só pode cadastrar o próprio envelope; confirmação é ação
-- separada e nunca recebe um booleano de confiança enviado pelo cliente.
create function crypto_flow_model.register_envelope(
 p_couple uuid,p_epoch integer,p_actor uuid,p_user uuid,p_fingerprint text,p_envelope text
) returns void language plpgsql as $func$
begin
 if p_actor is distinct from p_user then raise exception 'cannot_register_for_another_member'; end if;
 if not exists(select 1 from crypto_flow_model.members
  where couple_id=p_couple and user_id=p_actor and revoked_at is null)
 then raise exception 'member_not_active'; end if;
 if not exists(select 1 from crypto_flow_model.epochs
  where couple_id=p_couple and epoch=p_epoch and status='pending')
 then raise exception 'epoch_not_pending'; end if;
 if length(p_fingerprint)<>64 or p_fingerprint !~ '^[A-F0-9]+$' or length(p_envelope)<21 then
  raise exception 'invalid_member_envelope';
 end if;
 if exists(select 1 from crypto_flow_model.member_envelopes
  where couple_id=p_couple and user_id=p_actor and public_fingerprint=p_fingerprint)
 then raise exception 'public_key_must_rotate'; end if;
 insert into crypto_flow_model.member_envelopes
 (couple_id,epoch,user_id,public_fingerprint,dek_envelope,fingerprint_confirmed)
 values(p_couple,p_epoch,p_actor,p_fingerprint,p_envelope,false);
end $func$;

create function crypto_flow_model.confirm_own_fingerprint(
 p_couple uuid,p_epoch integer,p_actor uuid,p_expected_fingerprint text
) returns void language plpgsql as $func$
begin
 update crypto_flow_model.member_envelopes e
 set fingerprint_confirmed=true
 from crypto_flow_model.members m, crypto_flow_model.epochs ep
 where e.couple_id=p_couple and e.epoch=p_epoch and e.user_id=p_actor
  and e.public_fingerprint=p_expected_fingerprint
  and m.couple_id=e.couple_id and m.user_id=e.user_id and m.revoked_at is null
  and ep.couple_id=e.couple_id and ep.epoch=e.epoch and ep.status='pending';
 if not found then raise exception 'own_fingerprint_confirmation_mismatch'; end if;
end $func$;

create function crypto_flow_model.reencrypt_history(p_couple uuid,p_epoch integer)
returns void language plpgsql as $$
begin
 if not exists(select 1 from crypto_flow_model.epochs
  where couple_id=p_couple and epoch=p_epoch and status='pending')
 then raise exception 'epoch_not_pending'; end if;
 update crypto_flow_model.records set epoch=p_epoch,
  envelope=jsonb_build_object('v',1,'alg','A256GCM','iv','new-iv','ct','client-ciphertext')
 where couple_id=p_couple and epoch<>p_epoch;
 update crypto_flow_model.quiz_answers set epoch=p_epoch,
  answer_envelope='new-private-answer-envelope',creator_envelope=null,shared_at=null
 where couple_id=p_couple and epoch<>p_epoch;
end $$;

create function crypto_flow_model.activate_epoch(p_couple uuid,p_epoch integer)
returns void language plpgsql as $$
declare v_active integer; v_envelopes integer;
begin
 perform 1 from crypto_flow_model.couples where id=p_couple for update;
 if not found then raise exception 'couple_not_found'; end if;
 if not exists(select 1 from crypto_flow_model.epochs
  where couple_id=p_couple and epoch=p_epoch and status='pending')
 then raise exception 'epoch_not_pending'; end if;
 select count(*) into v_active from crypto_flow_model.members
  where couple_id=p_couple and revoked_at is null;
 select count(*) into v_envelopes from crypto_flow_model.member_envelopes e
  join crypto_flow_model.members m using(couple_id,user_id)
  where e.couple_id=p_couple and e.epoch=p_epoch and m.revoked_at is null
   and e.fingerprint_confirmed;
 if v_active=0 or v_envelopes<>v_active then raise exception 'missing_confirmed_member_envelope'; end if;
 if exists(select 1 from crypto_flow_model.records where couple_id=p_couple and epoch<>p_epoch)
 then raise exception 'records_not_reencrypted'; end if;
 if exists(select 1 from crypto_flow_model.quiz_answers where couple_id=p_couple and epoch<>p_epoch)
 then raise exception 'quiz_answers_not_reencrypted'; end if;
 update crypto_flow_model.epochs set status='retired'
  where couple_id=p_couple and status in ('active','rotation_required');
 update crypto_flow_model.epochs set status='active'
  where couple_id=p_couple and epoch=p_epoch;
 update crypto_flow_model.members set crypto_join_state='ready'
  where couple_id=p_couple and revoked_at is null;
 update crypto_flow_model.couples set current_epoch=p_epoch,crypto_state='active'
  where id=p_couple;
end $$;

create function crypto_flow_model.can_read_record(p_couple uuid,p_epoch integer,p_user uuid)
returns boolean language sql stable as $$
 select exists(
  select 1 from crypto_flow_model.members m
  join crypto_flow_model.epochs e on e.couple_id=m.couple_id
  join crypto_flow_model.member_envelopes k on k.couple_id=e.couple_id and k.epoch=e.epoch and k.user_id=m.user_id
  where m.couple_id=p_couple and m.user_id=p_user and m.revoked_at is null
   and m.crypto_join_state='ready' and e.epoch=p_epoch
   and e.status in ('active','rotation_required')
   and exists(select 1 from crypto_flow_model.couples cp
     where cp.id=p_couple and cp.current_epoch=p_epoch
       and cp.crypto_state in ('active','rotation_required','join_pending'))
   and k.fingerprint_confirmed
 )
$$;

create function crypto_flow_model.can_read_answer(p_quiz uuid,p_user uuid)
returns boolean language sql stable as $$
 select exists(select 1 from crypto_flow_model.quiz_answers a
  where a.quiz_id=p_quiz and
   (a.responder_id=p_user or (a.creator_id=p_user and a.shared_at is not null and a.creator_envelope is not null)))
$$;

create function crypto_flow_model.share_answer(p_quiz uuid,p_responder uuid,p_creator_envelope text)
returns void language plpgsql as $$
begin
 update crypto_flow_model.quiz_answers set creator_envelope=p_creator_envelope,shared_at=now()
  where quiz_id=p_quiz and responder_id=p_responder;
 if not found then raise exception 'answer_not_owned'; end if;
end $$;

create function crypto_flow_model.revoke_answer_share(p_quiz uuid,p_responder uuid)
returns void language plpgsql as $$
begin
 update crypto_flow_model.quiz_answers set creator_envelope=null,shared_at=null
  where quiz_id=p_quiz and responder_id=p_responder;
 if not found then raise exception 'answer_not_owned'; end if;
end $$;

-- Fixtures: casal original, dois membros, época inicial e um registro/quiz.
insert into crypto_flow_model.couples(id) values('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa');
insert into crypto_flow_model.members(couple_id,user_id,slot,member_role) values
 ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','11111111-1111-4111-8111-111111111111',1,'owner'),
 ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','22222222-2222-4222-8222-222222222222',2,'member');
select crypto_flow_model.begin_epoch('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',1);
select crypto_flow_model.register_envelope('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',1,'11111111-1111-4111-8111-111111111111','11111111-1111-4111-8111-111111111111',repeat('A',64),'envelope-user-a-epoch-1');
select crypto_flow_model.register_envelope('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',1,'22222222-2222-4222-8222-222222222222','22222222-2222-4222-8222-222222222222',repeat('B',64),'envelope-user-b-epoch-1');
do $test$ begin
 begin
  perform crypto_flow_model.register_envelope('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',1,'11111111-1111-4111-8111-111111111111','22222222-2222-4222-8222-222222222222',repeat('F',64),'forbidden-envelope');
  raise exception 'member_registered_key_for_another_user';
 exception when others then
  if sqlerrm='member_registered_key_for_another_user' then raise; end if;
  if sqlerrm<>'cannot_register_for_another_member' then raise; end if;
 end;
 begin
  perform crypto_flow_model.activate_epoch('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',1);
  raise exception 'epoch_activated_without_fingerprint_confirmation';
 exception when others then
  if sqlerrm='epoch_activated_without_fingerprint_confirmation' then raise; end if;
  if sqlerrm<>'missing_confirmed_member_envelope' then raise; end if;
 end;
end $test$;
do $fingerprint$ begin
 begin perform crypto_flow_model.confirm_own_fingerprint('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',1,'11111111-1111-4111-8111-111111111111',repeat('B',64)); raise exception 'confirmed_other_fingerprint';
 exception when others then if sqlerrm='confirmed_other_fingerprint' then raise; end if; if sqlerrm<>'own_fingerprint_confirmation_mismatch' then raise; end if; end;
end $fingerprint$;
select crypto_flow_model.confirm_own_fingerprint('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',1,'11111111-1111-4111-8111-111111111111',repeat('A',64));
select crypto_flow_model.confirm_own_fingerprint('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',1,'22222222-2222-4222-8222-222222222222',repeat('B',64));

select crypto_flow_model.activate_epoch('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',1);
insert into crypto_flow_model.records values(
 'aaaaaaaa-0000-4000-8000-000000000001','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',1,'opaque',
 'bbbbbbbb-0000-4000-8000-000000000001','{"v":1,"alg":"A256GCM","iv":"old-iv","ct":"old-ciphertext"}'
);
insert into crypto_flow_model.quiz_answers values(
 'cccccccc-0000-4000-8000-000000000001','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
 '22222222-2222-4222-8222-222222222222','11111111-1111-4111-8111-111111111111',
 1,'private-answer-envelope',null,null
);
do $$ begin
 if not crypto_flow_model.can_read_answer('cccccccc-0000-4000-8000-000000000001','22222222-2222-4222-8222-222222222222') then raise exception 'respondent_cannot_read_own_answer'; end if;
 if crypto_flow_model.can_read_answer('cccccccc-0000-4000-8000-000000000001','11111111-1111-4111-8111-111111111111') then raise exception 'creator_reads_unshared_answer'; end if;
end $$;

-- Saída do proprietário: revoga membro e congela a época no mesmo statement/transação.
select crypto_flow_model.leave_couple('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','11111111-1111-4111-8111-111111111111');
do $flow$ begin
 if exists(select 1 from crypto_flow_model.members where user_id='11111111-1111-4111-8111-111111111111' and revoked_at is null) then raise exception 'leaver_still_active'; end if;
 if (select status from crypto_flow_model.epochs where couple_id='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa' and epoch=1)<>'rotation_required' then raise exception 'epoch_not_frozen_with_leave'; end if;
 if not exists(select 1 from crypto_flow_model.members where user_id='22222222-2222-4222-8222-222222222222' and slot=1 and member_role='owner' and revoked_at is null) then raise exception 'successor_not_promoted'; end if;
 if crypto_flow_model.can_read_record('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',1,'11111111-1111-4111-8111-111111111111') then raise exception 'leaver_can_read_epoch'; end if;
 if not crypto_flow_model.can_read_record('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',1,'22222222-2222-4222-8222-222222222222') then raise exception 'remaining_member_cannot_read_frozen_history_for_reencryption'; end if;
end $flow$;

-- Rotação solo: somente o membro restante recebe envelope; histórico recriptografado antes da ativação.
select crypto_flow_model.begin_epoch('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',2);
select crypto_flow_model.register_envelope('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',2,'22222222-2222-4222-8222-222222222222','22222222-2222-4222-8222-222222222222',repeat('C',64),'solo-envelope-epoch-2');
select crypto_flow_model.confirm_own_fingerprint('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',2,'22222222-2222-4222-8222-222222222222',repeat('C',64));
do $$ begin
 begin perform crypto_flow_model.activate_epoch('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',2); raise exception 'activation_without_reencryption_allowed'; exception when others then if sqlerrm='activation_without_reencryption_allowed' then raise; end if; if sqlerrm<>'records_not_reencrypted' then raise; end if; end;
end $$;
select crypto_flow_model.reencrypt_history('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',2);
select crypto_flow_model.activate_epoch('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',2);
do $$ begin
 if not crypto_flow_model.can_read_record('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',2,'22222222-2222-4222-8222-222222222222') then raise exception 'remaining_member_cannot_read_solo_epoch'; end if;
end $$;

-- Reentrada da mesma identidade por convite: membro volta como pendente e não lê conteúdo.
insert into crypto_flow_model.invites values(
 'dddddddd-0000-4000-8000-000000000001','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
 '22222222-2222-4222-8222-222222222222',now()+interval '1 day',null,null
);
insert into crypto_flow_model.invite_requests values(
 'eeeeeeee-0000-4000-8000-000000000001','dddddddd-0000-4000-8000-000000000001',
 '11111111-1111-4111-8111-111111111111','pending'
);
select crypto_flow_model.review_invite('eeeeeeee-0000-4000-8000-000000000001','22222222-2222-4222-8222-222222222222',true);
do $$ begin
 if (select crypto_join_state from crypto_flow_model.members where user_id='11111111-1111-4111-8111-111111111111')<>'pending' then raise exception 'rejoin_not_pending'; end if;
 if crypto_flow_model.can_read_record('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',2,'11111111-1111-4111-8111-111111111111') then raise exception 'rejoined_member_reads_before_key_exchange'; end if;
 if not crypto_flow_model.can_read_record('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',2,'22222222-2222-4222-8222-222222222222') then raise exception 'remaining_member_cannot_read_frozen_history_after_rejoin'; end if;
 if (select crypto_state from crypto_flow_model.couples where id='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa')<>'join_pending' then raise exception 'couple_not_join_pending'; end if;
end $$;

-- Nova época para os dois; reentrada exige impressão digital nova e envelope confirmado.
select crypto_flow_model.begin_epoch('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',3);
select crypto_flow_model.register_envelope('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',3,'22222222-2222-4222-8222-222222222222','22222222-2222-4222-8222-222222222222',repeat('D',64),'owner-envelope-epoch-3');
select crypto_flow_model.confirm_own_fingerprint('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',3,'22222222-2222-4222-8222-222222222222',repeat('D',64));
select crypto_flow_model.register_envelope('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',3,'11111111-1111-4111-8111-111111111111','11111111-1111-4111-8111-111111111111',repeat('E',64),'returning-envelope-epoch-3');
select crypto_flow_model.confirm_own_fingerprint('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',3,'11111111-1111-4111-8111-111111111111',repeat('E',64));
select crypto_flow_model.reencrypt_history('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',3);
select crypto_flow_model.activate_epoch('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',3);
do $$ begin
 if not crypto_flow_model.can_read_record('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',3,'11111111-1111-4111-8111-111111111111') then raise exception 'rejoined_member_cannot_read_after_activation'; end if;
 if exists(select 1 from crypto_flow_model.member_envelopes oldk join crypto_flow_model.member_envelopes newk using(couple_id,user_id) where oldk.couple_id='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa' and oldk.epoch=1 and newk.epoch=3 and oldk.public_fingerprint=newk.public_fingerprint) then raise exception 'old_public_key_reused'; end if;
 if exists(select 1 from crypto_flow_model.records where couple_id='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa' and epoch<>3) then raise exception 'old_epoch_record_remains'; end if;
end $$;

-- Compartilhamento de respostas: envelope do criador só aparece após ação explícita e pode ser revogado.
select crypto_flow_model.share_answer('cccccccc-0000-4000-8000-000000000001','22222222-2222-4222-8222-222222222222','creator-envelope-after-consent');
do $$ begin
 if not crypto_flow_model.can_read_answer('cccccccc-0000-4000-8000-000000000001','11111111-1111-4111-8111-111111111111') then raise exception 'creator_cannot_read_shared_answer'; end if;
end $$;
select crypto_flow_model.revoke_answer_share('cccccccc-0000-4000-8000-000000000001','22222222-2222-4222-8222-222222222222');
do $$ begin
 if crypto_flow_model.can_read_answer('cccccccc-0000-4000-8000-000000000001','11111111-1111-4111-8111-111111111111') then raise exception 'creator_reads_after_share_revoked'; end if;
 if not crypto_flow_model.can_read_answer('cccccccc-0000-4000-8000-000000000001','22222222-2222-4222-8222-222222222222') then raise exception 'responder_lost_own_answer'; end if;
end $$;

select 'Fluxo modelo aprovado: saída+congelamento, promoção, rotação solo, reentrada pendente, novos envelopes, recriptografia e privacidade de respostas.' as resultado;
 or length(p_envelope)<21 then
  raise exception 'invalid_member_envelope';
 end if;
 if exists(select 1 from crypto_flow_model.member_envelopes
  where couple_id=p_couple and user_id=p_actor and public_fingerprint=p_fingerprint)
 then raise exception 'public_key_must_rotate'; end if;
 insert into crypto_flow_model.member_envelopes
 (couple_id,epoch,user_id,public_fingerprint,dek_envelope,fingerprint_confirmed)
 values(p_couple,p_epoch,p_actor,p_fingerprint,p_envelope,false);
end $;

create function crypto_flow_model.confirm_own_fingerprint(
 p_couple uuid,p_epoch integer,p_actor uuid,p_expected_fingerprint text
) returns void language plpgsql as $
begin
 update crypto_flow_model.member_envelopes e
 set fingerprint_confirmed=true
 from crypto_flow_model.members m, crypto_flow_model.epochs ep
 where e.couple_id=p_couple and e.epoch=p_epoch and e.user_id=p_actor
  and e.public_fingerprint=p_expected_fingerprint
  and m.couple_id=e.couple_id and m.user_id=e.user_id and m.revoked_at is null
  and ep.couple_id=e.couple_id and ep.epoch=e.epoch and ep.status='pending';
 if not found then raise exception 'own_fingerprint_confirmation_mismatch'; end if;
end $;

create function crypto_flow_model.reencrypt_history(p_couple uuid,p_epoch integer)
returns void language plpgsql as $$
begin
 if not exists(select 1 from crypto_flow_model.epochs
  where couple_id=p_couple and epoch=p_epoch and status='pending')
 then raise exception 'epoch_not_pending'; end if;
 update crypto_flow_model.records set epoch=p_epoch,
  envelope=jsonb_build_object('v',1,'alg','A256GCM','iv','new-iv','ct','client-ciphertext')
 where couple_id=p_couple and epoch<>p_epoch;
 update crypto_flow_model.quiz_answers set epoch=p_epoch,
  answer_envelope='new-private-answer-envelope',creator_envelope=null,shared_at=null
 where couple_id=p_couple and epoch<>p_epoch;
end $$;

create function crypto_flow_model.activate_epoch(p_couple uuid,p_epoch integer)
returns void language plpgsql as $$
declare v_active integer; v_envelopes integer;
begin
 perform 1 from crypto_flow_model.couples where id=p_couple for update;
 if not found then raise exception 'couple_not_found'; end if;
 if not exists(select 1 from crypto_flow_model.epochs
  where couple_id=p_couple and epoch=p_epoch and status='pending')
 then raise exception 'epoch_not_pending'; end if;
 select count(*) into v_active from crypto_flow_model.members
  where couple_id=p_couple and revoked_at is null;
 select count(*) into v_envelopes from crypto_flow_model.member_envelopes e
  join crypto_flow_model.members m using(couple_id,user_id)
  where e.couple_id=p_couple and e.epoch=p_epoch and m.revoked_at is null
   and e.fingerprint_confirmed;
 if v_active=0 or v_envelopes<>v_active then raise exception 'missing_confirmed_member_envelope'; end if;
 if exists(select 1 from crypto_flow_model.records where couple_id=p_couple and epoch<>p_epoch)
 then raise exception 'records_not_reencrypted'; end if;
 if exists(select 1 from crypto_flow_model.quiz_answers where couple_id=p_couple and epoch<>p_epoch)
 then raise exception 'quiz_answers_not_reencrypted'; end if;
 update crypto_flow_model.epochs set status='retired'
  where couple_id=p_couple and status in ('active','rotation_required');
 update crypto_flow_model.epochs set status='active'
  where couple_id=p_couple and epoch=p_epoch;
 update crypto_flow_model.members set crypto_join_state='ready'
  where couple_id=p_couple and revoked_at is null;
 update crypto_flow_model.couples set current_epoch=p_epoch,crypto_state='active'
  where id=p_couple;
end $$;

create function crypto_flow_model.can_read_record(p_couple uuid,p_epoch integer,p_user uuid)
returns boolean language sql stable as $$
 select exists(
  select 1 from crypto_flow_model.members m
  join crypto_flow_model.epochs e on e.couple_id=m.couple_id
  join crypto_flow_model.member_envelopes k on k.couple_id=e.couple_id and k.epoch=e.epoch and k.user_id=m.user_id
  where m.couple_id=p_couple and m.user_id=p_user and m.revoked_at is null
   and m.crypto_join_state='ready' and e.epoch=p_epoch
   and e.status in ('active','rotation_required')
   and exists(select 1 from crypto_flow_model.couples cp
     where cp.id=p_couple and cp.current_epoch=p_epoch
       and cp.crypto_state in ('active','rotation_required','join_pending'))
   and k.fingerprint_confirmed
 )
$$;

create function crypto_flow_model.can_read_answer(p_quiz uuid,p_user uuid)
returns boolean language sql stable as $$
 select exists(select 1 from crypto_flow_model.quiz_answers a
  where a.quiz_id=p_quiz and
   (a.responder_id=p_user or (a.creator_id=p_user and a.shared_at is not null and a.creator_envelope is not null)))
$$;

create function crypto_flow_model.share_answer(p_quiz uuid,p_responder uuid,p_creator_envelope text)
returns void language plpgsql as $$
begin
 update crypto_flow_model.quiz_answers set creator_envelope=p_creator_envelope,shared_at=now()
  where quiz_id=p_quiz and responder_id=p_responder;
 if not found then raise exception 'answer_not_owned'; end if;
end $$;

create function crypto_flow_model.revoke_answer_share(p_quiz uuid,p_responder uuid)
returns void language plpgsql as $$
begin
 update crypto_flow_model.quiz_answers set creator_envelope=null,shared_at=null
  where quiz_id=p_quiz and responder_id=p_responder;
 if not found then raise exception 'answer_not_owned'; end if;
end $$;

-- Fixtures: casal original, dois membros, época inicial e um registro/quiz.
insert into crypto_flow_model.couples(id) values('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa');
insert into crypto_flow_model.members(couple_id,user_id,slot,member_role) values
 ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','11111111-1111-4111-8111-111111111111',1,'owner'),
 ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','22222222-2222-4222-8222-222222222222',2,'member');
select crypto_flow_model.begin_epoch('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',1);
select crypto_flow_model.register_envelope('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',1,'11111111-1111-4111-8111-111111111111',repeat('A',64),'envelope-user-a-epoch-1',true);
select crypto_flow_model.register_envelope('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',1,'22222222-2222-4222-8222-222222222222',repeat('B',64),'envelope-user-b-epoch-1',true);
select crypto_flow_model.activate_epoch('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',1);
insert into crypto_flow_model.records values(
 'aaaaaaaa-0000-4000-8000-000000000001','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',1,'opaque',
 'bbbbbbbb-0000-4000-8000-000000000001','{"v":1,"alg":"A256GCM","iv":"old-iv","ct":"old-ciphertext"}'
);
insert into crypto_flow_model.quiz_answers values(
 'cccccccc-0000-4000-8000-000000000001','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
 '22222222-2222-4222-8222-222222222222','11111111-1111-4111-8111-111111111111',
 1,'private-answer-envelope',null,null
);
do $$ begin
 if not crypto_flow_model.can_read_answer('cccccccc-0000-4000-8000-000000000001','22222222-2222-4222-8222-222222222222') then raise exception 'respondent_cannot_read_own_answer'; end if;
 if crypto_flow_model.can_read_answer('cccccccc-0000-4000-8000-000000000001','11111111-1111-4111-8111-111111111111') then raise exception 'creator_reads_unshared_answer'; end if;
end $$;

-- Saída do proprietário: revoga membro e congela a época no mesmo statement/transação.
select crypto_flow_model.leave_couple('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','11111111-1111-4111-8111-111111111111');
do $flow$ begin
 if exists(select 1 from crypto_flow_model.members where user_id='11111111-1111-4111-8111-111111111111' and revoked_at is null) then raise exception 'leaver_still_active'; end if;
 if (select status from crypto_flow_model.epochs where couple_id='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa' and epoch=1)<>'rotation_required' then raise exception 'epoch_not_frozen_with_leave'; end if;
 if not exists(select 1 from crypto_flow_model.members where user_id='22222222-2222-4222-8222-222222222222' and slot=1 and member_role='owner' and revoked_at is null) then raise exception 'successor_not_promoted'; end if;
 if crypto_flow_model.can_read_record('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',1,'11111111-1111-4111-8111-111111111111') then raise exception 'leaver_can_read_epoch'; end if;
 if not crypto_flow_model.can_read_record('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',1,'22222222-2222-4222-8222-222222222222') then raise exception 'remaining_member_cannot_read_frozen_history_for_reencryption'; end if;
end $flow$;

-- Rotação solo: somente o membro restante recebe envelope; histórico recriptografado antes da ativação.
select crypto_flow_model.begin_epoch('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',2);
select crypto_flow_model.register_envelope('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',2,'22222222-2222-4222-8222-222222222222',repeat('C',64),'solo-envelope-epoch-2',true);
do $$ begin
 begin perform crypto_flow_model.activate_epoch('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',2); raise exception 'activation_without_reencryption_allowed'; exception when others then if sqlerrm='activation_without_reencryption_allowed' then raise; end if; if sqlerrm<>'records_not_reencrypted' then raise; end if; end;
end $$;
select crypto_flow_model.reencrypt_history('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',2);
select crypto_flow_model.activate_epoch('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',2);
do $$ begin
 if not crypto_flow_model.can_read_record('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',2,'22222222-2222-4222-8222-222222222222') then raise exception 'remaining_member_cannot_read_solo_epoch'; end if;
end $$;

-- Reentrada da mesma identidade por convite: membro volta como pendente e não lê conteúdo.
insert into crypto_flow_model.invites values(
 'dddddddd-0000-4000-8000-000000000001','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
 '22222222-2222-4222-8222-222222222222',now()+interval '1 day',null,null
);
insert into crypto_flow_model.invite_requests values(
 'eeeeeeee-0000-4000-8000-000000000001','dddddddd-0000-4000-8000-000000000001',
 '11111111-1111-4111-8111-111111111111','pending'
);
select crypto_flow_model.review_invite('eeeeeeee-0000-4000-8000-000000000001','22222222-2222-4222-8222-222222222222',true);
do $$ begin
 if (select crypto_join_state from crypto_flow_model.members where user_id='11111111-1111-4111-8111-111111111111')<>'pending' then raise exception 'rejoin_not_pending'; end if;
 if crypto_flow_model.can_read_record('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',2,'11111111-1111-4111-8111-111111111111') then raise exception 'rejoined_member_reads_before_key_exchange'; end if;
 if not crypto_flow_model.can_read_record('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',2,'22222222-2222-4222-8222-222222222222') then raise exception 'remaining_member_cannot_read_frozen_history_after_rejoin'; end if;
 if (select crypto_state from crypto_flow_model.couples where id='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa')<>'join_pending' then raise exception 'couple_not_join_pending'; end if;
end $$;

-- Nova época para os dois; reentrada exige impressão digital nova e envelope confirmado.
select crypto_flow_model.begin_epoch('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',3);
select crypto_flow_model.register_envelope('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',3,'22222222-2222-4222-8222-222222222222',repeat('D',64),'owner-envelope-epoch-3',true);
select crypto_flow_model.register_envelope('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',3,'11111111-1111-4111-8111-111111111111',repeat('E',64),'returning-envelope-epoch-3',true);
select crypto_flow_model.reencrypt_history('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',3);
select crypto_flow_model.activate_epoch('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',3);
do $$ begin
 if not crypto_flow_model.can_read_record('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',3,'11111111-1111-4111-8111-111111111111') then raise exception 'rejoined_member_cannot_read_after_activation'; end if;
 if exists(select 1 from crypto_flow_model.member_envelopes oldk join crypto_flow_model.member_envelopes newk using(couple_id,user_id) where oldk.couple_id='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa' and oldk.epoch=1 and newk.epoch=3 and oldk.public_fingerprint=newk.public_fingerprint) then raise exception 'old_public_key_reused'; end if;
 if exists(select 1 from crypto_flow_model.records where couple_id='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa' and epoch<>3) then raise exception 'old_epoch_record_remains'; end if;
end $$;

-- Compartilhamento de respostas: envelope do criador só aparece após ação explícita e pode ser revogado.
select crypto_flow_model.share_answer('cccccccc-0000-4000-8000-000000000001','22222222-2222-4222-8222-222222222222','creator-envelope-after-consent');
do $$ begin
 if not crypto_flow_model.can_read_answer('cccccccc-0000-4000-8000-000000000001','11111111-1111-4111-8111-111111111111') then raise exception 'creator_cannot_read_shared_answer'; end if;
end $$;
select crypto_flow_model.revoke_answer_share('cccccccc-0000-4000-8000-000000000001','22222222-2222-4222-8222-222222222222');
do $$ begin
 if crypto_flow_model.can_read_answer('cccccccc-0000-4000-8000-000000000001','11111111-1111-4111-8111-111111111111') then raise exception 'creator_reads_after_share_revoked'; end if;
 if not crypto_flow_model.can_read_answer('cccccccc-0000-4000-8000-000000000001','22222222-2222-4222-8222-222222222222') then raise exception 'responder_lost_own_answer'; end if;
end $$;

select 'Fluxo modelo aprovado: saída+congelamento, promoção, rotação solo, reentrada pendente, novos envelopes, recriptografia e privacidade de respostas.' as resultado;

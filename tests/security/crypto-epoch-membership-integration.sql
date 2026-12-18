-- Testa os RPCs reais de saida e aprovacao com o helper de rotacao.
-- PostgreSQL descartavel; nao conecta ao Supabase de producao.
\set ON_ERROR_STOP on

insert into auth.users(id) values
 ('55555555-5555-4555-8555-555555555555'),
 ('66666666-6666-4666-8666-666666666666');

insert into public.couples(id,created_by) values
 ('cccccccc-cccc-4ccc-8ccc-cccccccccccc','55555555-5555-4555-8555-555555555555');

insert into public.couple_members(couple_id,user_id,slot,member_role,joined_at)
values
 ('cccccccc-cccc-4ccc-8ccc-cccccccccccc','55555555-5555-4555-8555-555555555555',1,'owner','2026-12-01T00:00:00Z'),
 ('cccccccc-cccc-4ccc-8ccc-cccccccccccc','66666666-6666-4666-8666-666666666666',2,'member','2026-12-02T00:00:00Z');

-- Se a atualizacao de membership ocorrer mas o helper falhar, toda a saida
-- deve sofrer rollback. Simula estado criptografico ausente.
delete from public.couple_crypto_state
 where couple_id='cccccccc-cccc-4ccc-8ccc-cccccccccccc';

set role service_role;
do $atomic_leave$ begin
  begin
    perform public.leave_couple('55555555-5555-4555-8555-555555555555');
    raise exception 'leave_succeeded_without_crypto_state';
  exception when others then
    if sqlerrm='leave_succeeded_without_crypto_state' then raise; end if;
    if sqlerrm<>'crypto_state_missing' then raise; end if;
  end;
end $atomic_leave$;
reset role;

do $rollback_check$ begin
  if not exists(
    select 1 from public.couple_members
     where couple_id='cccccccc-cccc-4ccc-8ccc-cccccccccccc'
       and user_id='55555555-5555-4555-8555-555555555555'
       and revoked_at is null
  ) then
    raise exception 'leave_membership_change_not_rolled_back';
  end if;
end $rollback_check$;

insert into public.couple_crypto_state(couple_id)
values('cccccccc-cccc-4ccc-8ccc-cccccccccccc');

-- Saida valida: revoga quem saiu, promove o membro restante e marca rotacao.
set role service_role;
select public.leave_couple('55555555-5555-4555-8555-555555555555');
reset role;

do $leave_state$ begin
  if not exists(
    select 1 from public.couple_members
     where couple_id='cccccccc-cccc-4ccc-8ccc-cccccccccccc'
       and user_id='55555555-5555-4555-8555-555555555555'
       and revoked_at is not null
  ) then raise exception 'leaver_not_revoked'; end if;

  if not exists(
    select 1 from public.couple_members
     where couple_id='cccccccc-cccc-4ccc-8ccc-cccccccccccc'
       and user_id='66666666-6666-4666-8666-666666666666'
       and revoked_at is null and slot=1 and member_role='owner'
  ) then raise exception 'remaining_member_not_promoted'; end if;

  if (select status from public.couple_crypto_state
      where couple_id='cccccccc-cccc-4ccc-8ccc-cccccccccccc') <> 'rotation_required'
  then raise exception 'leave_did_not_mark_crypto_rotation'; end if;
end $leave_state$;

-- Novo convite da identidade revogada: a aprovacao deve reativar a linha,
-- mudar joined_at e marcar join_pending na mesma transacao.
insert into public.couple_invites(
 id,couple_id,created_by,expires_at
) values (
 'dddddddd-dddd-4ddd-8ddd-dddddddddddd',
 'cccccccc-cccc-4ccc-8ccc-cccccccccccc',
 '66666666-6666-4666-8666-666666666666',
 pg_catalog.now()+interval '1 day'
);

insert into public.couple_invite_requests(id,invite_id,requester_id)
values(
 'eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee',
 'dddddddd-dddd-4ddd-8ddd-dddddddddddd',
 '55555555-5555-4555-8555-555555555555'
);

set role service_role;
select public.review_couple_invite_request(
 'eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee',
 '66666666-6666-4666-8666-666666666666',
 true
);
reset role;

do $rejoin_state$ begin
  if not exists(
    select 1 from public.couple_members
     where couple_id='cccccccc-cccc-4ccc-8ccc-cccccccccccc'
       and user_id='55555555-5555-4555-8555-555555555555'
       and revoked_at is null and slot=2 and member_role='member'
       and joined_at > '2026-12-01T00:00:00Z'
  ) then raise exception 'rejoin_did_not_create_new_membership_generation'; end if;

  if (select status from public.couple_crypto_state
      where couple_id='cccccccc-cccc-4ccc-8ccc-cccccccccccc') <> 'join_pending'
  then raise exception 'rejoin_did_not_mark_crypto_join_pending'; end if;

  if (select status from public.couple_invite_requests
      where id='eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee') <> 'approved'
  then raise exception 'invite_request_not_approved'; end if;
end $rejoin_state$;

do $function_grants$ begin
  if pg_catalog.has_function_privilege('anon','public.leave_couple(uuid)','execute') then
    raise exception 'anon_can_execute_leave_couple';
  end if;
  if pg_catalog.has_function_privilege('authenticated','public.review_couple_invite_request(uuid,uuid,boolean)','execute') then
    raise exception 'authenticated_can_execute_review_rpc';
  end if;
  if not pg_catalog.has_function_privilege('service_role','public.leave_couple(uuid)','execute') then
    raise exception 'service_role_cannot_execute_leave_rpc';
  end if;
end $function_grants$;

select 'Integracao atomica aprovada: saida, rollback, promocao, reentrada e rotacao criptografica.' as resultado;

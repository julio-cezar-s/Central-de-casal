create or replace function public.cancel_couple_invite(p_invite_id uuid,p_actor_id uuid)
returns jsonb language plpgsql security definer set search_path = ''
as $function$
declare v_invite public.couple_invites%rowtype;
begin
  if p_invite_id is null or p_actor_id is null then
    raise exception 'invalid_request' using errcode = '22023';
  end if;
  select i.* into v_invite from public.couple_invites i where i.id=p_invite_id for update;
  if not found or v_invite.created_by<>p_actor_id then
    raise exception 'invite_unavailable' using errcode = 'P0002';
  end if;
  if not exists(select 1 from public.couple_members m where m.couple_id=v_invite.couple_id and m.user_id=p_actor_id and m.slot=1 and m.member_role='owner' and m.revoked_at is null) then
    raise exception 'not_authorized' using errcode = '42501';
  end if;
  if v_invite.consumed_at is not null or v_invite.canceled_at is not null then
    raise exception 'invite_unavailable' using errcode = 'P0002';
  end if;
  update public.couple_invites set canceled_at=pg_catalog.now() where id=v_invite.id;
  update public.couple_invite_requests set status='canceled',reviewed_at=pg_catalog.now(),reviewed_by=p_actor_id where invite_id=v_invite.id and status='pending';
  return pg_catalog.jsonb_build_object('status','canceled');
end;
$function$;
revoke all on function public.cancel_couple_invite(uuid,uuid) from public,anon,authenticated;
grant execute on function public.cancel_couple_invite(uuid,uuid) to service_role;
comment on function public.cancel_couple_invite(uuid,uuid) is 'Cancela um convite não consumido e seus pedidos pendentes em uma transação; execução exclusiva do servidor.';
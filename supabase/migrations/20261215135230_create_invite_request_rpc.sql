create or replace function public.create_couple_invite_request(p_invite_id uuid,p_requester_id uuid)
returns uuid language plpgsql security definer set search_path = ''
as $function$
declare v_invite public.couple_invites%rowtype; v_request_id uuid; v_couple_status text;
begin
  if p_invite_id is null or p_requester_id is null then raise exception 'invalid_request' using errcode='22023'; end if;
  select i.* into v_invite from public.couple_invites i where i.id=p_invite_id for update;
  if not found or v_invite.expires_at<=pg_catalog.now() or v_invite.consumed_at is not null or v_invite.canceled_at is not null or v_invite.created_by=p_requester_id then
    raise exception 'invite_unavailable' using errcode='P0002';
  end if;
  select c.status into v_couple_status from public.couples c where c.id=v_invite.couple_id;
  if not found or v_couple_status<>'active' then raise exception 'invite_unavailable' using errcode='P0002'; end if;
  if exists(select 1 from public.couple_members m where m.user_id=p_requester_id and m.revoked_at is null) then
    raise exception 'identity_already_linked' using errcode='23505';
  end if;
  insert into public.couple_invite_requests(invite_id,requester_id) values(p_invite_id,p_requester_id)
  on conflict(invite_id,requester_id) do nothing returning id into v_request_id;
  if v_request_id is not null then return v_request_id; end if;
  select r.id into v_request_id from public.couple_invite_requests r where r.invite_id=p_invite_id and r.requester_id=p_requester_id and r.status='pending';
  if v_request_id is null then raise exception 'request_already_processed' using errcode='23505'; end if;
  return v_request_id;
end;
$function$;
revoke all on function public.create_couple_invite_request(uuid,uuid) from public,anon,authenticated;
grant execute on function public.create_couple_invite_request(uuid,uuid) to service_role;
comment on function public.create_couple_invite_request(uuid,uuid) is 'Valida convite e registra pedido de entrada atomicamente, sob bloqueio do convite; execução exclusiva do servidor.';
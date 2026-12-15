create index couple_invites_active_by_creator
  on public.couple_invites(created_by, expires_at desc)
  where consumed_at is null and canceled_at is null;

create or replace function public.review_couple_invite_request(
  p_request_id uuid,
  p_actor_id uuid,
  p_approve boolean
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_request public.couple_invite_requests%rowtype;
  v_invite public.couple_invites%rowtype;
  v_couple_status text;
  v_member_count integer;
begin
  if p_request_id is null or p_actor_id is null or p_approve is null then
    raise exception 'invalid_request' using errcode = '22023';
  end if;

  select r.*
    into v_request
    from public.couple_invite_requests r
   where r.id = p_request_id
   for update;

  if not found or v_request.status <> 'pending' then
    raise exception 'request_unavailable' using errcode = 'P0002';
  end if;

  select i.*
    into v_invite
    from public.couple_invites i
   where i.id = v_request.invite_id
   for update;

  if not found then
    raise exception 'invite_unavailable' using errcode = 'P0002';
  end if;

  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(v_invite.couple_id::text, 0)
  );

  select c.status
    into v_couple_status
    from public.couples c
   where c.id = v_invite.couple_id
   for update;

  if not found or v_couple_status <> 'active' then
    raise exception 'couple_unavailable' using errcode = 'P0002';
  end if;

  if not exists (
    select 1
      from public.couple_members m
     where m.couple_id = v_invite.couple_id
       and m.user_id = p_actor_id
       and m.slot = 1
       and m.member_role = 'owner'
       and m.revoked_at is null
  ) or v_invite.created_by <> p_actor_id then
    raise exception 'not_authorized' using errcode = '42501';
  end if;

  if p_approve then
    if v_invite.expires_at <= pg_catalog.now()
       or v_invite.consumed_at is not null
       or v_invite.canceled_at is not null
       or v_request.requester_id = p_actor_id then
      raise exception 'invite_unavailable' using errcode = 'P0002';
    end if;

    if exists (
      select 1
        from public.couple_members m
       where m.user_id = v_request.requester_id
         and m.revoked_at is null
    ) then
      raise exception 'requester_already_linked' using errcode = '23505';
    end if;

    select pg_catalog.count(*)
      into v_member_count
      from public.couple_members m
     where m.couple_id = v_invite.couple_id
       and m.revoked_at is null;

    if v_member_count >= 2 or exists (
      select 1
        from public.couple_members m
       where m.couple_id = v_invite.couple_id
         and m.slot = 2
         and m.revoked_at is null
    ) then
      raise exception 'couple_full' using errcode = '23505';
    end if;

    insert into public.couple_members (
      couple_id, user_id, member_role, slot
    ) values (
      v_invite.couple_id, v_request.requester_id, 'member', 2
    );

    update public.couple_invites
       set consumed_at = pg_catalog.now(),
           accepted_by = v_request.requester_id
     where id = v_invite.id;

    update public.couple_invite_requests
       set status = 'approved',
           reviewed_at = pg_catalog.now(),
           reviewed_by = p_actor_id
     where id = v_request.id;

    return pg_catalog.jsonb_build_object(
      'status', 'approved',
      'couple_id', v_invite.couple_id,
      'member_id', v_request.requester_id
    );
  end if;

  update public.couple_invite_requests
     set status = 'rejected',
         reviewed_at = pg_catalog.now(),
         reviewed_by = p_actor_id
   where id = v_request.id;

  return pg_catalog.jsonb_build_object('status', 'rejected');
end;
$function$;

revoke all on function public.review_couple_invite_request(uuid, uuid, boolean)
  from public, anon, authenticated;
grant execute on function public.review_couple_invite_request(uuid, uuid, boolean)
  to service_role;

comment on function public.review_couple_invite_request(uuid, uuid, boolean) is
  'Aprova ou recusa um pedido de entrada. A aprovação consome o convite e cria o segundo membro atomicamente; execução exclusiva do servidor.';

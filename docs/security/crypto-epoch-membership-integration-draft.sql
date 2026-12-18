-- RASCUNHO: NAO APLICAR EM PRODUCAO.
-- Integra a rotacao criptografica aos RPCs reais de saida e aprovacao de convite.
-- Depende de docs/security/crypto-epoch-schema-draft.sql ja aplicado no mesmo
-- banco de testes. Nao habilita sync e nao altera couple_records/quizzes.
--
-- IMPORTANTE: estes RPCs sao executados somente pelo service_role. O Edge Function
-- deve continuar derivando p_actor_id de ctx.userClaims.id, nunca do body do cliente.
-- A identidade e autorizacao HTTP sao verificadas antes de chamar estes RPCs.
--
-- A ordem original de locks e preservada:
-- advisory lock do casal -> couples FOR UPDATE -> alteracoes de membership.
-- O helper private.cc_mark_crypto_rotation() e chamado depois da alteracao,
-- dentro da mesma transacao, e reutiliza o mesmo lock (transacional/reentrante).

create or replace function public.leave_couple(p_actor_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_member public.couple_members%rowtype;
  v_other public.couple_members%rowtype;
  v_couple_status text;
begin
  if p_actor_id is null then
    raise exception 'invalid_request' using errcode = '22023';
  end if;

  select m.*
    into v_member
    from public.couple_members m
   where m.user_id = p_actor_id
     and m.revoked_at is null
   limit 1;

  if not found then
    raise exception 'not_linked' using errcode = 'P0002';
  end if;

  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(v_member.couple_id::text, 0)
  );

  select c.status
    into v_couple_status
    from public.couples c
   where c.id = v_member.couple_id
   for update;

  if not found or v_couple_status <> 'active' then
    raise exception 'couple_unavailable' using errcode = 'P0002';
  end if;

  select m.*
    into v_member
    from public.couple_members m
   where m.couple_id = v_member.couple_id
     and m.user_id = p_actor_id
     and m.revoked_at is null
   for update;

  if not found then
    raise exception 'not_linked' using errcode = 'P0002';
  end if;

  select m.*
    into v_other
    from public.couple_members m
   where m.couple_id = v_member.couple_id
     and m.user_id <> p_actor_id
     and m.revoked_at is null
   for update;

  if not found then
    raise exception 'last_member_cannot_leave' using errcode = '23514';
  end if;

  update public.couple_members
     set revoked_at = pg_catalog.now()
   where couple_id = v_member.couple_id
     and user_id = p_actor_id
     and revoked_at is null;

  -- A revogacao e o congelamento da epoca pertencem a mesma transacao.
  -- O helper reutiliza o advisory lock e bloqueia couples/state antes do commit.
  perform private.cc_mark_crypto_rotation(v_member.couple_id,'member_left');

  if v_member.slot = 1 then
    update public.couple_members
       set slot = 1,
           member_role = 'owner'
     where couple_id = v_other.couple_id
       and user_id = v_other.user_id
       and revoked_at is null;
  end if;

  return pg_catalog.jsonb_build_object(
    'status', 'left',
    'couple_id', v_member.couple_id,
    'successor_promoted', v_member.slot = 1
  );
end;
$function$;

revoke all on function public.leave_couple(uuid)
  from public, anon, authenticated;
grant execute on function public.leave_couple(uuid)
  to service_role;

comment on function public.leave_couple(uuid) is
  'Desvincula somente a identidade solicitante; exige outro membro ativo e promove o membro restante a responsável quando necessário. Execução exclusiva do servidor.';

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
  v_invite_id uuid;
  v_couple_status text;
  v_member_count integer;
begin
  if p_request_id is null or p_actor_id is null or p_approve is null then
    raise exception 'invalid_request' using errcode = '22023';
  end if;

  select r.invite_id
    into v_invite_id
    from public.couple_invite_requests r
   where r.id = p_request_id;

  if not found then
    raise exception 'request_unavailable' using errcode = 'P0002';
  end if;

  select i.*
    into v_invite
    from public.couple_invites i
   where i.id = v_invite_id
   for update;

  if not found then
    raise exception 'invite_unavailable' using errcode = 'P0002';
  end if;

  select r.*
    into v_request
    from public.couple_invite_requests r
   where r.id = p_request_id
   for update;

  if not found or v_request.status <> 'pending' or v_request.invite_id <> v_invite.id then
    raise exception 'request_unavailable' using errcode = 'P0002';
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
      couple_id, user_id, member_role, slot, joined_at, revoked_at
    ) values (
      v_invite.couple_id, v_request.requester_id, 'member', 2,
      pg_catalog.now(), null
    )
    on conflict (couple_id, user_id) do update
       set member_role = 'member',
           slot = 2,
           joined_at = pg_catalog.now(),
           revoked_at = null;

    -- A reentrada gera uma nova geracao de membership e exige nova epoca/chaves.
    -- A marcacao e atomica com a reativacao da associacao.
    perform private.cc_mark_crypto_rotation(v_invite.couple_id,'member_joined');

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
  'Aprova ou recusa um pedido de entrada; permite reativar a associação histórica da mesma identidade após novo convite, sem duplicar o membro.';

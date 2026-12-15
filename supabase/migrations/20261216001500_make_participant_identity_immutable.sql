-- A identificação pessoal é definida uma única vez pela própria identidade autenticada.
-- O consentimento pode ser revogado sem apagar nem reclassificar registros já compartilhados.

create or replace function private.set_my_couple_sharing(
  p_person_role text,
  p_libido_share_enabled boolean
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_user_id uuid := (select auth.uid());
  v_couple_id uuid;
  v_current_person_role text;
begin
  if v_user_id is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;

  if p_person_role is not null and p_person_role not in ('ela','ele') then
    raise exception 'Invalid participant role' using errcode = '22023';
  end if;

  if p_libido_share_enabled is null then
    raise exception 'Sharing preference is required' using errcode = '22023';
  end if;

  if p_libido_share_enabled and p_person_role is null then
    raise exception 'Participant role must be confirmed before sharing' using errcode = '22023';
  end if;

  select cm.couple_id, cm.person_role
    into v_couple_id, v_current_person_role
    from public.couple_members cm
    join public.couples c on c.id = cm.couple_id
   where cm.user_id = v_user_id
     and cm.revoked_at is null
     and c.status = 'active'
   for update of cm;

  if not found then
    raise exception 'Active couple membership required' using errcode = '42501';
  end if;

  if v_current_person_role is not null
     and p_person_role is distinct from v_current_person_role then
    raise exception 'Participant identity cannot be changed after confirmation' using errcode = '22023';
  end if;

  if p_person_role is not null and exists (
    select 1
      from public.couple_members other_member
     where other_member.couple_id = v_couple_id
       and other_member.user_id <> v_user_id
       and other_member.revoked_at is null
       and other_member.person_role = p_person_role
  ) then
    raise exception 'Participant role is already assigned' using errcode = '23505';
  end if;

  update public.couple_members
     set person_role = coalesce(v_current_person_role, p_person_role),
         libido_share_enabled = p_libido_share_enabled
   where couple_id = v_couple_id
     and user_id = v_user_id
     and revoked_at is null;

  return pg_catalog.jsonb_build_object(
    'person_role', coalesce(v_current_person_role, p_person_role),
    'libido_share_enabled', p_libido_share_enabled
  );
end;
$function$;

revoke all on function private.set_my_couple_sharing(text, boolean)
  from public, anon, authenticated;
grant execute on function private.set_my_couple_sharing(text, boolean)
  to authenticated;

comment on function private.set_my_couple_sharing(text, boolean) is
  'Define uma única vez a identificação do participante autenticado e permite alterar apenas seu próprio consentimento de compartilhamento de libido.';

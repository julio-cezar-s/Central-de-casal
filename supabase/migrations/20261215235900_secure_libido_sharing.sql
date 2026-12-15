-- Identidade e consentimento de libido controlados pelo servidor.
-- O consentimento começa desativado; nenhuma preferência local é considerada autorização.

alter table public.couple_members
  add column if not exists person_role text,
  add column if not exists libido_share_enabled boolean not null default false;

alter table public.couple_members
  drop constraint if exists couple_members_person_role_check;

alter table public.couple_members
  add constraint couple_members_person_role_check
  check (person_role is null or person_role in ('ela','ele'));

create unique index if not exists couple_members_active_person_role_unique
  on public.couple_members(couple_id, person_role)
  where revoked_at is null and person_role is not null;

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

  select cm.couple_id
    into v_couple_id
    from public.couple_members cm
    join public.couples c on c.id = cm.couple_id
   where cm.user_id = v_user_id
     and cm.revoked_at is null
     and c.status = 'active'
   for update of cm;

  if not found then
    raise exception 'Active couple membership required' using errcode = '42501';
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
     set person_role = p_person_role,
         libido_share_enabled = p_libido_share_enabled
   where couple_id = v_couple_id
     and user_id = v_user_id
     and revoked_at is null;

  return pg_catalog.jsonb_build_object(
    'person_role', p_person_role,
    'libido_share_enabled', p_libido_share_enabled
  );
end;
$function$;

revoke all on function private.set_my_couple_sharing(text, boolean)
  from public, anon, authenticated;
grant execute on function private.set_my_couple_sharing(text, boolean)
  to authenticated;

create or replace function public.set_my_couple_sharing(
  p_person_role text,
  p_libido_share_enabled boolean
)
returns jsonb
language sql
security invoker
set search_path = ''
as $function$
  select private.set_my_couple_sharing(p_person_role, p_libido_share_enabled);
$function$;

revoke all on function public.set_my_couple_sharing(text, boolean)
  from public, anon;
grant execute on function public.set_my_couple_sharing(text, boolean)
  to authenticated;

create or replace function private.validate_libido_sharing_consent()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $function$
begin
  if new.record_type <> 'libido' then
    return new;
  end if;

  if (select auth.uid()) is null
     or new.updated_by is distinct from (select auth.uid())
     or not exists (
       select 1
         from public.couple_members cm
        where cm.couple_id = new.couple_id
          and cm.user_id = (select auth.uid())
          and cm.revoked_at is null
          and cm.person_role = new.data->>'role'
          and cm.libido_share_enabled is true
     ) then
    raise exception 'Libido record requires the authenticated participant identity and active sharing consent'
      using errcode = '42501';
  end if;

  return new;
end;
$function$;

revoke all on function private.validate_libido_sharing_consent()
  from public, anon;

drop trigger if exists couple_records_validate_libido_sharing
  on public.couple_records;

create trigger couple_records_validate_libido_sharing
before insert or update of record_type, data
on public.couple_records
for each row
execute function private.validate_libido_sharing_consent();

comment on column public.couple_members.person_role is
  'Identificação ela/ele confirmada pela própria identidade autenticada; não é inferida pelo slot.';
comment on column public.couple_members.libido_share_enabled is
  'Consentimento explícito, individual e controlado pelo servidor para novos registros de libido compartilhados.';

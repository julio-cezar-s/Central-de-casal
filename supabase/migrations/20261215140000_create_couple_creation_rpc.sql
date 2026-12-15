create or replace function private.create_couple()
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := (select auth.uid());
  v_couple_id uuid;
begin
  if v_user_id is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;

  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(v_user_id::text, 0)
  );

  if exists (
    select 1
    from public.couple_members cm
    join public.couples c on c.id = cm.couple_id
    where cm.user_id = v_user_id
      and cm.revoked_at is null
      and c.status = 'active'
  ) then
    raise exception 'This identity already belongs to an active couple'
      using errcode = '23505';
  end if;

  insert into public.couples (created_by)
  values (v_user_id)
  returning id into v_couple_id;

  insert into public.couple_members (
    couple_id, user_id, member_role, slot
  )
  values (
    v_couple_id, v_user_id, 'owner', 1
  );

  insert into public.couple_settings (
    couple_id, data, created_by, updated_by
  )
  values (
    v_couple_id, '{}'::jsonb, v_user_id, v_user_id
  );

  return v_couple_id;
end;
$$;

create or replace function public.create_couple()
returns uuid
language sql
security invoker
set search_path = ''
as $$
  select private.create_couple();
$$;

revoke all on function private.create_couple() from public, anon, authenticated;
grant execute on function private.create_couple() to authenticated;

revoke all on function public.create_couple() from public, anon;
grant execute on function public.create_couple() to authenticated;

comment on function public.create_couple() is
  'Cria atomicamente o espaço do casal e registra a identidade autenticada como responsável da primeira vaga.';

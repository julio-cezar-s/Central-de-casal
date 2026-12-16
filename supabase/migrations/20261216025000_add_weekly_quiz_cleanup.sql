-- Adiciona a frequência semanal à limpeza automática de quizzes.
alter table public.couple_quiz_cleanup_settings
  drop constraint if exists couple_quiz_cleanup_settings_interval_unit_check;

alter table public.couple_quiz_cleanup_settings
  add constraint couple_quiz_cleanup_settings_interval_unit_check
  check (interval_unit in ('hour', 'day', 'week', 'month'));

create or replace function public.cc_set_quiz_cleanup_settings(
  p_enabled boolean,
  p_interval_unit text
)
returns table (
  enabled boolean,
  interval_unit text,
  next_run_at timestamptz,
  last_run_at timestamptz
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_couple_id uuid;
  v_next_run_at timestamptz;
begin
  if (select auth.uid()) is null then
    raise exception 'É necessário estar conectado.' using errcode = '28000';
  end if;

  if p_enabled is null
     or p_interval_unit is null
     or p_interval_unit not in ('hour', 'day', 'week', 'month') then
    raise exception 'Intervalo de limpeza inválido.' using errcode = '22023';
  end if;

  select cm.couple_id into v_couple_id
  from public.couple_members cm
  where cm.user_id = (select auth.uid())
    and cm.revoked_at is null
  limit 1;

  if v_couple_id is null
     or not private.is_active_couple_member(v_couple_id) then
    raise exception 'Este aparelho não está vinculado a um espaço ativo.' using errcode = '42501';
  end if;

  if exists (
    select 1
    from public.couple_quiz_cleanup_settings s
    where s.couple_id = v_couple_id
      and s.user_id = (select auth.uid())
      and s.enabled = p_enabled
      and s.interval_unit = p_interval_unit
  ) then
    return query
    select s.enabled, s.interval_unit, s.next_run_at, s.last_run_at
    from public.couple_quiz_cleanup_settings s
    where s.couple_id = v_couple_id
      and s.user_id = (select auth.uid());
    return;
  end if;

  if p_enabled then
    v_next_run_at := pg_catalog.now() + case p_interval_unit
      when 'hour' then interval '1 hour'
      when 'day' then interval '1 day'
      when 'week' then interval '1 week'
      when 'month' then interval '1 month'
    end;
  else
    v_next_run_at := null;
  end if;

  insert into public.couple_quiz_cleanup_settings (
    couple_id, user_id, enabled, interval_unit, next_run_at, updated_at
  )
  values (
    v_couple_id, (select auth.uid()), p_enabled, p_interval_unit,
    v_next_run_at, pg_catalog.now()
  )
  on conflict (couple_id, user_id) do update
    set enabled = excluded.enabled,
        interval_unit = excluded.interval_unit,
        next_run_at = excluded.next_run_at,
        updated_at = excluded.updated_at;

  return query
  select s.enabled, s.interval_unit, s.next_run_at, s.last_run_at
  from public.couple_quiz_cleanup_settings s
  where s.couple_id = v_couple_id
    and s.user_id = (select auth.uid());
end;
$$;

create or replace function private.cc_run_due_quiz_cleanup()
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  r record;
  v_now timestamptz := pg_catalog.clock_timestamp();
begin
  update public.couple_quiz_cleanup_settings s
  set enabled = false,
      next_run_at = null,
      updated_at = v_now
  where s.enabled
    and not exists (
      select 1
      from public.couple_members cm
      where cm.couple_id = s.couple_id
        and cm.user_id = s.user_id
        and cm.revoked_at is null
    );

  for r in
    select s.couple_id, s.user_id, s.interval_unit
    from public.couple_quiz_cleanup_settings s
    join public.couple_members cm
      on cm.couple_id = s.couple_id
     and cm.user_id = s.user_id
     and cm.revoked_at is null
    where s.enabled
      and s.next_run_at <= v_now
    order by s.next_run_at
    for update of s skip locked
  loop
    delete from public.couple_quizzes q
    where q.couple_id = r.couple_id
      and q.created_by = r.user_id;

    update public.couple_quiz_cleanup_settings s
    set last_run_at = v_now,
        next_run_at = v_now + case r.interval_unit
          when 'hour' then interval '1 hour'
          when 'day' then interval '1 day'
          when 'week' then interval '1 week'
          when 'month' then interval '1 month'
        end,
        updated_at = v_now
    where s.couple_id = r.couple_id
      and s.user_id = r.user_id;
  end loop;
end;
$$;

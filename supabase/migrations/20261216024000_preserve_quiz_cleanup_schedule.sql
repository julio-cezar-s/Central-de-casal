-- Evita que salvar novamente a mesma configuração adie a próxima limpeza.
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
     or p_interval_unit not in ('hour', 'day', 'month') then
    raise exception 'Informe uma configuração de limpeza válida.' using errcode = '22023';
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

  -- Salvar sem mudar a regra não reinicia o relógio da próxima execução.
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

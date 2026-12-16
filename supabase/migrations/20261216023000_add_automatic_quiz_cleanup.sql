-- Limpeza automática individual dos quizzes criados por cada participante.
-- O agendamento roda no banco, mesmo quando os aparelhos estão offline.

create extension if not exists pg_cron with schema pg_catalog;

create table public.couple_quiz_cleanup_settings (
  couple_id uuid not null references public.couples(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  enabled boolean not null default false,
  interval_unit text not null default 'day'
    check (interval_unit in ('hour', 'day', 'month')),
  next_run_at timestamptz,
  last_run_at timestamptz,
  updated_at timestamptz not null default now(),
  primary key (couple_id, user_id),
  check (
    (enabled and next_run_at is not null)
    or (not enabled and next_run_at is null)
  )
);

comment on table public.couple_quiz_cleanup_settings is
  'Configuração individual da limpeza automática dos quizzes criados por cada participante.';

alter table public.couple_quiz_cleanup_settings enable row level security;
revoke all on public.couple_quiz_cleanup_settings from public, anon, authenticated;

create or replace function public.cc_get_quiz_cleanup_settings()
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
begin
  if (select auth.uid()) is null then
    raise exception 'É necessário estar conectado.' using errcode = '28000';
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

  return query
  select coalesce(s.enabled, false),
         coalesce(s.interval_unit, 'day'),
         s.next_run_at,
         s.last_run_at
  from (select 1) seed
  left join public.couple_quiz_cleanup_settings s
    on s.couple_id = v_couple_id
   and s.user_id = (select auth.uid());
end;
$$;

revoke all on function public.cc_get_quiz_cleanup_settings() from public, anon;
grant execute on function public.cc_get_quiz_cleanup_settings() to authenticated;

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

  if p_interval_unit not in ('hour', 'day', 'month') then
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

revoke all on function public.cc_set_quiz_cleanup_settings(boolean, text) from public, anon;
grant execute on function public.cc_set_quiz_cleanup_settings(boolean, text) to authenticated;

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
  -- Uma associação revogada nunca pode continuar autorizando limpezas.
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
          when 'month' then interval '1 month'
        end,
        updated_at = v_now
    where s.couple_id = r.couple_id
      and s.user_id = r.user_id;
  end loop;
end;
$$;

revoke all on function private.cc_run_due_quiz_cleanup() from public, anon, authenticated;

do $$
declare
  v_job_id bigint;
begin
  select jobid into v_job_id
  from cron.job
  where jobname = 'cc-couple-quiz-cleanup';

  if v_job_id is not null then
    perform cron.unschedule(v_job_id);
  end if;

  perform cron.schedule(
    'cc-couple-quiz-cleanup',
    '* * * * *',
    'select private.cc_run_due_quiz_cleanup();'
  );
end;
$$;

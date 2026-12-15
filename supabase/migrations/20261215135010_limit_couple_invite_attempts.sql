create table public.couple_invite_attempt_limits (
  user_id uuid primary key references auth.users(id) on delete cascade,
  window_started_at timestamptz not null default now(),
  attempt_count integer not null default 0 check (attempt_count >= 0),
  updated_at timestamptz not null default now()
);

alter table public.couple_invite_attempt_limits enable row level security;
revoke all on public.couple_invite_attempt_limits from public, anon, authenticated;

create or replace function public.register_couple_invite_attempt(p_user_id uuid)
returns boolean
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_count integer;
begin
  if p_user_id is null then
    raise exception 'invalid_request' using errcode = '22023';
  end if;

  insert into public.couple_invite_attempt_limits (
    user_id, window_started_at, attempt_count, updated_at
  ) values (
    p_user_id, pg_catalog.now(), 1, pg_catalog.now()
  )
  on conflict (user_id) do update
    set window_started_at = case
          when public.couple_invite_attempt_limits.window_started_at
               <= pg_catalog.now() - interval '15 minutes'
          then pg_catalog.now()
          else public.couple_invite_attempt_limits.window_started_at
        end,
        attempt_count = case
          when public.couple_invite_attempt_limits.window_started_at
               <= pg_catalog.now() - interval '15 minutes'
          then 1
          else public.couple_invite_attempt_limits.attempt_count + 1
        end,
        updated_at = pg_catalog.now()
  returning attempt_count into v_count;

  delete from public.couple_invite_attempt_limits
   where window_started_at <= pg_catalog.now() - interval '1 day'
     and user_id <> p_user_id;

  return v_count <= 10;
end;
$function$;

revoke all on function public.register_couple_invite_attempt(uuid)
  from public, anon, authenticated;
grant execute on function public.register_couple_invite_attempt(uuid)
  to service_role;

comment on table public.couple_invite_attempt_limits is
  'Rate limit por identidade para tentativas de localizar convites; sem acesso direto pelo cliente.';

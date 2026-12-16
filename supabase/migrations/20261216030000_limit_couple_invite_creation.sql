-- Limite atômico de criação de convites por identidade.
-- Mantém a tabela de tentativas de entrada independente.

create table public.couple_invite_creation_limits (
  user_id uuid primary key references auth.users(id) on delete cascade,
  window_started_at timestamptz not null default now(),
  creation_count integer not null default 0 check (creation_count >= 0),
  updated_at timestamptz not null default now()
);

alter table public.couple_invite_creation_limits enable row level security;
revoke all on public.couple_invite_creation_limits from public, anon, authenticated;
grant all on public.couple_invite_creation_limits to service_role;

create or replace function public.register_couple_invite_creation(p_user_id uuid)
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

  insert into public.couple_invite_creation_limits (
    user_id, window_started_at, creation_count, updated_at
  ) values (
    p_user_id, pg_catalog.now(), 1, pg_catalog.now()
  )
  on conflict (user_id) do update
    set window_started_at = case
          when public.couple_invite_creation_limits.window_started_at
               <= pg_catalog.now() - interval '15 minutes'
          then pg_catalog.now()
          else public.couple_invite_creation_limits.window_started_at
        end,
        creation_count = case
          when public.couple_invite_creation_limits.window_started_at
               <= pg_catalog.now() - interval '15 minutes'
          then 1
          else public.couple_invite_creation_limits.creation_count + 1
        end,
        updated_at = pg_catalog.now()
  returning creation_count into v_count;

  delete from public.couple_invite_creation_limits
   where window_started_at <= pg_catalog.now() - interval '1 day'
     and user_id <> p_user_id;

  return v_count <= 3;
end;
$function$;

revoke all on function public.register_couple_invite_creation(uuid)
  from public, anon, authenticated;
grant execute on function public.register_couple_invite_creation(uuid)
  to service_role;

comment on table public.couple_invite_creation_limits is
  'Rate limit de criação de convites: até 3 por identidade a cada 15 minutos; sem acesso direto pelo cliente.';

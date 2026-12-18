-- Banco descartavel PostgreSQL 17; nao representa migracao de producao.
\set ON_ERROR_STOP on
do $roles$
begin
  if not exists (select 1 from pg_roles where rolname='anon') then create role anon nologin; end if;
  if not exists (select 1 from pg_roles where rolname='authenticated') then create role authenticated nologin; end if;
  if not exists (select 1 from pg_roles where rolname='service_role') then create role service_role nologin bypassrls; end if;
end
$roles$;

create schema auth;
create schema private;
grant usage on schema auth, private to anon, authenticated, service_role;
create table auth.users(id uuid primary key);
create function auth.uid() returns uuid
language sql stable
as $$
  select nullif(pg_catalog.current_setting('request.jwt.claim.sub', true),'')::uuid
$$;
grant execute on function auth.uid() to anon, authenticated, service_role;

create table public.couples(
  id uuid primary key,
  created_by uuid not null references auth.users(id),
  status text not null default 'active' check(status in ('active','closed'))
);
create table public.couple_members(
  couple_id uuid not null references public.couples(id),
  user_id uuid not null references auth.users(id),
  slot smallint not null check(slot in (1,2)),
  member_role text not null default 'member' check(member_role in ('owner','member')),
  joined_at timestamptz not null default now(),
  revoked_at timestamptz,
  primary key(couple_id,user_id)
);
create function private.is_active_couple_member(p_couple_id uuid)
returns boolean language sql stable security definer set search_path=''
as $$
 select exists(
  select 1 from public.couple_members cm
  join public.couples c on c.id=cm.couple_id
  where cm.couple_id=p_couple_id and cm.user_id=(select auth.uid())
    and cm.revoked_at is null and c.status='active'
 )
$$;
grant execute on function private.is_active_couple_member(uuid) to authenticated;


-- Tabelas minimas para testar os RPCs reais de convite em isolamento.
create table public.couple_invites(
 id uuid primary key,
 couple_id uuid not null references public.couples(id),
 created_by uuid not null references auth.users(id),
 expires_at timestamptz not null,
 consumed_at timestamptz,
 canceled_at timestamptz,
 accepted_by uuid
);
create table public.couple_invite_requests(
 id uuid primary key,
 invite_id uuid not null references public.couple_invites(id),
 requester_id uuid not null references auth.users(id),
 status text not null default 'pending' check(status in ('pending','approved','rejected')),
 reviewed_at timestamptz,
 reviewed_by uuid
);

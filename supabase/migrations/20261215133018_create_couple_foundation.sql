create schema if not exists private;
revoke all on schema private from public;
grant usage on schema private to authenticated;

create table public.couples (
 id uuid primary key default gen_random_uuid(),
 created_by uuid not null references auth.users(id) on delete restrict,
 status text not null default 'active' check (status in ('active','closed')),
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now()
);
create table public.couple_members (
 couple_id uuid not null references public.couples(id) on delete restrict,
 user_id uuid not null references auth.users(id) on delete restrict,
 member_role text not null default 'member' check (member_role in ('owner','member')),
 slot smallint not null check (slot in (1,2)),
 joined_at timestamptz not null default now(),
 revoked_at timestamptz,
 primary key (couple_id,user_id)
);
create unique index couple_members_one_active_slot on public.couple_members(couple_id,slot) where revoked_at is null;
create unique index couple_members_one_active_couple_per_user on public.couple_members(user_id) where revoked_at is null;
create index couple_members_user_lookup on public.couple_members(user_id,couple_id) where revoked_at is null;

create table public.couple_invites (
 id uuid primary key default gen_random_uuid(),
 couple_id uuid not null references public.couples(id) on delete restrict,
 created_by uuid not null references auth.users(id) on delete restrict,
 token_hash text not null check (token_hash ~ '^[0-9a-f]{64}$'),
 code_hash text check (code_hash is null or code_hash ~ '^[0-9a-f]{64}$'),
 expires_at timestamptz not null,
 consumed_at timestamptz,
 canceled_at timestamptz,
 accepted_by uuid references auth.users(id) on delete restrict,
 created_at timestamptz not null default now(),
 constraint couple_invites_expiration_after_creation check (expires_at > created_at),
 constraint couple_invites_not_consumed_and_canceled check (not (consumed_at is not null and canceled_at is not null)),
 constraint couple_invites_acceptance_consistent check (
  (consumed_at is null and accepted_by is null) or (consumed_at is not null and accepted_by is not null)
 )
);
create unique index couple_invites_token_hash_unique on public.couple_invites(token_hash);
create unique index couple_invites_code_hash_unique on public.couple_invites(code_hash) where code_hash is not null;
create index couple_invites_couple_active on public.couple_invites(couple_id,expires_at)
 where consumed_at is null and canceled_at is null;

create table public.couple_records (
 id uuid primary key default gen_random_uuid(),
 couple_id uuid not null references public.couples(id) on delete restrict,
 record_type text not null check (length(record_type) between 1 and 64),
 record_key text not null check (length(record_key) between 1 and 160),
 data jsonb not null check (jsonb_typeof(data) = 'object'),
 created_by uuid not null references auth.users(id) on delete restrict,
 updated_by uuid not null references auth.users(id) on delete restrict,
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 revision bigint not null default 1 check (revision > 0),
 deleted_at timestamptz,
 constraint couple_records_key_unique unique (couple_id,record_type,record_key)
);
create index couple_records_couple_updated on public.couple_records(couple_id,updated_at desc);
create index couple_records_couple_type on public.couple_records(couple_id,record_type,updated_at desc);

create table public.couple_settings (
 couple_id uuid primary key references public.couples(id) on delete restrict,
 data jsonb not null default '{}'::jsonb check (jsonb_typeof(data) = 'object'),
 created_by uuid not null references auth.users(id) on delete restrict,
 updated_by uuid not null references auth.users(id) on delete restrict,
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 revision bigint not null default 1 check (revision > 0)
);
create table public.couple_audit (
 id uuid primary key default gen_random_uuid(),
 couple_id uuid not null references public.couples(id) on delete restrict,
 actor_id uuid not null references auth.users(id) on delete restrict,
 entity_type text not null check (length(entity_type) between 1 and 64),
 entity_id uuid not null,
 action text not null check (action in ('insert','update','delete')),
 revision bigint not null check (revision > 0),
 created_at timestamptz not null default now()
);
create index couple_audit_couple_created on public.couple_audit(couple_id,created_at desc);

create or replace function private.is_active_couple_member(p_couple_id uuid)
returns boolean language sql stable security definer set search_path = ''
as $$
 select exists (
  select 1 from public.couple_members cm
  join public.couples c on c.id = cm.couple_id
  where cm.couple_id = p_couple_id
   and cm.user_id = (select auth.uid())
   and cm.revoked_at is null
   and c.status = 'active'
 );
$$;
revoke all on function private.is_active_couple_member(uuid) from public,anon;
grant execute on function private.is_active_couple_member(uuid) to authenticated;

create or replace function private.stamp_shared_row()
returns trigger language plpgsql security invoker set search_path = ''
as $$
begin
 if (select auth.uid()) is null then
  raise exception 'Authentication required' using errcode = '28000';
 end if;
 if tg_op = 'INSERT' then
  new.created_by := (select auth.uid());
  new.updated_by := (select auth.uid());
  new.created_at := now();
  new.updated_at := now();
  new.revision := 1;
 else
  if new.couple_id is distinct from old.couple_id then
   raise exception 'couple_id is immutable' using errcode = '22000';
  end if;
  if tg_table_name = 'couple_records'
   and (new.id is distinct from old.id or new.record_type is distinct from old.record_type or new.record_key is distinct from old.record_key) then
   raise exception 'Record identity fields are immutable' using errcode = '22000';
  end if;
  new.created_by := old.created_by;
  new.created_at := old.created_at;
  new.updated_by := (select auth.uid());
  new.updated_at := now();
  new.revision := old.revision + 1;
 end if;
 return new;
end;
$$;

create or replace function private.audit_shared_row()
returns trigger language plpgsql security definer set search_path = ''
as $$
declare
 v_entity_id uuid;
 v_action text;
begin
 if (select auth.uid()) is null then
  raise exception 'Authentication required' using errcode = '28000';
 end if;
 v_action := case when tg_op = 'INSERT' then 'insert' else 'update' end;
 if tg_table_name = 'couple_records' then
  v_entity_id := new.id;
  if tg_op = 'UPDATE' and old.deleted_at is null and new.deleted_at is not null then
   v_action := 'delete';
  end if;
 else
  v_entity_id := new.couple_id;
 end if;
 insert into public.couple_audit(couple_id,actor_id,entity_type,entity_id,action,revision)
 values (new.couple_id,(select auth.uid()),tg_table_name,v_entity_id,v_action,new.revision);
 return new;
end;
$$;
revoke all on function private.stamp_shared_row() from public,anon;
revoke all on function private.audit_shared_row() from public,anon;

create trigger couple_records_stamp before insert or update on public.couple_records
 for each row execute function private.stamp_shared_row();
create trigger couple_records_audit after insert or update on public.couple_records
 for each row execute function private.audit_shared_row();
create trigger couple_settings_stamp before insert or update on public.couple_settings
 for each row execute function private.stamp_shared_row();
create trigger couple_settings_audit after insert or update on public.couple_settings
 for each row execute function private.audit_shared_row();

alter table public.couples enable row level security;
alter table public.couple_members enable row level security;
alter table public.couple_invites enable row level security;
alter table public.couple_records enable row level security;
alter table public.couple_settings enable row level security;
alter table public.couple_audit enable row level security;

create policy couples_select_for_members on public.couples for select to authenticated
 using ((select private.is_active_couple_member(id)));
create policy couple_members_select_for_members on public.couple_members for select to authenticated
 using ((select private.is_active_couple_member(couple_id)));
create policy couple_records_select_for_members on public.couple_records for select to authenticated
 using ((select private.is_active_couple_member(couple_id)));
create policy couple_records_insert_for_members on public.couple_records for insert to authenticated
 with check ((select private.is_active_couple_member(couple_id)));
create policy couple_records_update_for_members on public.couple_records for update to authenticated
 using ((select private.is_active_couple_member(couple_id)))
 with check ((select private.is_active_couple_member(couple_id)));
create policy couple_settings_select_for_members on public.couple_settings for select to authenticated
 using ((select private.is_active_couple_member(couple_id)));
create policy couple_settings_insert_for_members on public.couple_settings for insert to authenticated
 with check ((select private.is_active_couple_member(couple_id)));
create policy couple_settings_update_for_members on public.couple_settings for update to authenticated
 using ((select private.is_active_couple_member(couple_id)))
 with check ((select private.is_active_couple_member(couple_id)));
create policy couple_audit_select_for_members on public.couple_audit for select to authenticated
 using ((select private.is_active_couple_member(couple_id)));

revoke all on public.couples,public.couple_members,public.couple_invites,public.couple_records,public.couple_settings,public.couple_audit from anon,authenticated;
grant select on public.couples,public.couple_members,public.couple_audit to authenticated;
grant select,insert,update on public.couple_records,public.couple_settings to authenticated;

comment on table public.couples is 'Espaços compartilhados entre no máximo duas identidades ativas.';
comment on table public.couple_members is 'Participantes ativos ou revogados de cada espaço de casal.';
comment on table public.couple_invites is 'Convites de uso único; somente hashes são armazenados e o cliente não acessa a tabela diretamente.';
comment on table public.couple_records is 'Registros compartilhados versionados; exclusões são representadas por deleted_at.';
comment on table public.couple_settings is 'Configurações compartilhadas; preferências locais ficam no dispositivo.';
comment on table public.couple_audit is 'Metadados de autoria e alterações, sem cópia do conteúdo sensível dos registros.';

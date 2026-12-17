-- Bootstrap mínimo para executar os validadores reais em PostgreSQL descartável.
-- Helpers reproduzem os contratos de tipo/limite usados pelo schema Supabase.

create schema if not exists private;
create schema if not exists auth;

do $roles$ begin
  if not exists (select 1 from pg_catalog.pg_roles where rolname = 'anon') then
    create role anon nologin;
  end if;
  if not exists (select 1 from pg_catalog.pg_roles where rolname = 'authenticated') then
    create role authenticated nologin;
  end if;
end $roles$;

create or replace function auth.uid()
returns uuid language sql stable
as $$ select nullif(current_setting('test.auth_uid', true), '')::uuid $$;

create or replace function private.cc_is_valid_text_array(p_value jsonb, p_max_items integer, p_max_length integer)
returns boolean language plpgsql immutable
set search_path = ''
as $$
declare v_item jsonb;
begin
  if pg_catalog.jsonb_typeof(p_value) is distinct from 'array' then return false; end if;
  if pg_catalog.jsonb_array_length(p_value) > p_max_items then return false; end if;
  for v_item in select value from pg_catalog.jsonb_array_elements(p_value) loop
    if pg_catalog.jsonb_typeof(v_item) is distinct from 'string'
       or pg_catalog.char_length(v_item #>> '{}') > p_max_length then return false; end if;
  end loop;
  return true;
end;
$$;

create or replace function private.cc_is_integer_between(p_value jsonb, p_min integer, p_max integer)
returns boolean language plpgsql immutable
set search_path = ''
as $$
declare v_text text;
begin
  if pg_catalog.jsonb_typeof(p_value) is distinct from 'number' then return false; end if;
  v_text := p_value::text;
  if v_text !~ '^-?[0-9]+$' then return false; end if;
  return v_text::numeric between p_min and p_max;
end;
$$;

create or replace function private.cc_is_valid_iso_date(p_value text)
returns boolean language plpgsql immutable
set search_path = ''
as $$
begin
  if p_value is null or p_value !~ '^\d{4}-\d{2}-\d{2}$' then return false; end if;
  return pg_catalog.to_char(p_value::date, 'YYYY-MM-DD') = p_value;
exception when others then return false;
end;
$$;

create or replace function private.validate_couple_record_payload()
returns trigger language plpgsql
as $$ begin return new; end; $$;

create table public.couple_members (
  couple_id uuid not null,
  user_id uuid not null,
  revoked_at timestamptz,
  person_role text not null,
  libido_share_enabled boolean not null default false
);

insert into public.couple_members(couple_id,user_id,person_role,libido_share_enabled)
values ('11111111-1111-4111-8111-111111111111',
        'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','ela',true);

create or replace function private.validate_libido_sharing_consent()
returns trigger
language plpgsql
set search_path to ''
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

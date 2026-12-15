-- Valida os registros compartilhados no próprio PostgreSQL.
-- Mantém a allowlist alinhada a js/services/sync.js e rejeita campos extras.

create or replace function private.cc_is_valid_iso_date(p_value text)
returns boolean
language plpgsql
immutable
set search_path = ''
as $$
declare
  v_date date;
begin
  if p_value is null or p_value !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' then
    return false;
  end if;
  begin
    v_date := p_value::date;
    return pg_catalog.to_char(v_date, 'YYYY-MM-DD') = p_value;
  exception when others then
    return false;
  end;
end;
$$;

create or replace function private.cc_is_valid_text_array(
  p_value jsonb,
  p_max_items integer,
  p_max_length integer
)
returns boolean
language plpgsql
immutable
set search_path = ''
as $$
declare
  v_item jsonb;
begin
  if pg_catalog.jsonb_typeof(p_value) <> 'array' then
    return false;
  end if;
  if pg_catalog.jsonb_array_length(p_value) > p_max_items then
    return false;
  end if;
  for v_item in select value from pg_catalog.jsonb_array_elements(p_value)
  loop
    if pg_catalog.jsonb_typeof(v_item) <> 'string'
       or pg_catalog.char_length(v_item #>> '{}') > p_max_length then
      return false;
    end if;
  end loop;
  return true;
end;
$$;

create or replace function private.cc_is_integer_between(
  p_value jsonb,
  p_min numeric,
  p_max numeric
)
returns boolean
language plpgsql
immutable
set search_path = ''
as $
declare
  v_number numeric;
begin
  if pg_catalog.jsonb_typeof(p_value) is distinct from 'number' then
    return false;
  end if;
  v_number := (p_value #>> '{}')::numeric;
  return v_number = pg_catalog.trunc(v_number)
     and v_number between p_min and p_max;
end;
$;

revoke all on function private.cc_is_valid_iso_date(text) from public, anon;
revoke all on function private.cc_is_valid_text_array(jsonb, integer, integer) from public, anon;
revoke all on function private.cc_is_integer_between(jsonb, numeric, numeric) from public, anon;
grant execute on function private.cc_is_valid_iso_date(text) to authenticated;
grant execute on function private.cc_is_valid_text_array(jsonb, integer, integer) to authenticated;
grant execute on function private.cc_is_integer_between(jsonb, numeric, numeric) to authenticated;

create or replace function private.validate_couple_record_payload()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_allowed text[];
  v_key text;
  v_date text;
  v_time text;
  v_value jsonb;
begin
  if new.record_type not in (
    'alert', 'wellbeing', 'note', 'idea', 'mood', 'cycle_history', 'libido'
  ) then
    raise exception 'Unsupported shared record type' using errcode = '22023';
  end if;

  case new.record_type
    when 'alert' then
      v_allowed := array['sint','lvl','note','date','time','seen'];
    when 'wellbeing' then
      v_allowed := array['sint','mot','need','lvl','note','date','time','seen'];
    when 'note' then
      v_allowed := array['from','txt','date','time','seen'];
    when 'idea' then
      v_allowed := array['c','ti','note','who','done'];
    when 'mood' then
      v_allowed := array['date','value'];
    when 'cycle_history' then
      v_allowed := array['date'];
    when 'libido' then
      v_allowed := array['date','role','value'];
  end case;

  for v_key in select pg_catalog.jsonb_object_keys(new.data)
  loop
    if not (v_key = any(v_allowed)) then
      raise exception 'Unsupported field for shared record type %: %', new.record_type, v_key
        using errcode = '22023';
    end if;
  end loop;

  if new.record_type in ('alert','wellbeing') then
    if new.data ? 'sint' and not private.cc_is_valid_text_array(new.data->'sint',20,80) then
      raise exception 'Invalid sint field' using errcode = '22023';
    end if;
    if new.record_type = 'wellbeing' then
      if new.data ? 'mot' and not private.cc_is_valid_text_array(new.data->'mot',20,80) then
        raise exception 'Invalid mot field' using errcode = '22023';
      end if;
      if new.data ? 'need' and not private.cc_is_valid_text_array(new.data->'need',20,80) then
        raise exception 'Invalid need field' using errcode = '22023';
      end if;
    end if;
    if new.data ? 'lvl' and not private.cc_is_integer_between(new.data->'lvl',0,3) then
      raise exception 'Invalid lvl field' using errcode = '22023';
    end if;
    if new.data ? 'note' and (
      pg_catalog.jsonb_typeof(new.data->'note') <> 'string'
      or pg_catalog.char_length(new.data->>'note') > 2000
    ) then
      raise exception 'Invalid note field' using errcode = '22023';
    end if;

  elsif new.record_type = 'note' then
    if pg_catalog.jsonb_typeof(new.data->'from') is distinct from 'string'
       or new.data->>'from' not in ('ela','ele')
       or pg_catalog.jsonb_typeof(new.data->'txt') is distinct from 'string'
       or pg_catalog.char_length(new.data->>'txt') not between 1 and 500 then
      raise exception 'Invalid note record payload' using errcode = '22023';
    end if;
    if new.data ? 'seen' and pg_catalog.jsonb_typeof(new.data->'seen') <> 'boolean' then
      raise exception 'Invalid seen field' using errcode = '22023';
    end if;

  elsif new.record_type = 'idea' then
    if pg_catalog.jsonb_typeof(new.data->'c') is distinct from 'string'
       or new.data->>'c' not in ('fil','lug','pre','com','out')
       or pg_catalog.jsonb_typeof(new.data->'ti') is distinct from 'string'
       or pg_catalog.char_length(new.data->>'ti') not between 1 and 60 then
      raise exception 'Invalid idea record payload' using errcode = '22023';
    end if;
    if new.data ? 'note' and (
      pg_catalog.jsonb_typeof(new.data->'note') <> 'string'
      or pg_catalog.char_length(new.data->>'note') > 120
    ) then
      raise exception 'Invalid idea note field' using errcode = '22023';
    end if;
    if new.data ? 'who' and (
      pg_catalog.jsonb_typeof(new.data->'who') <> 'string'
      or pg_catalog.char_length(new.data->>'who') > 40
    ) then
      raise exception 'Invalid idea who field' using errcode = '22023';
    end if;
    if new.data ? 'done' and pg_catalog.jsonb_typeof(new.data->'done') <> 'boolean' then
      raise exception 'Invalid idea done field' using errcode = '22023';
    end if;

  elsif new.record_type in ('mood','cycle_history','libido') then
    if pg_catalog.jsonb_typeof(new.data->'date') is distinct from 'string'
       or not private.cc_is_valid_iso_date(new.data->>'date') then
      raise exception 'Invalid shared record date' using errcode = '22023';
    end if;
    if new.record_type = 'mood' or new.record_type = 'libido' then
      if not private.cc_is_integer_between(new.data->'value',1,5) then
        raise exception 'Invalid shared record value' using errcode = '22023';
      end if;
    end if;
    if new.record_type = 'libido' and (
      pg_catalog.jsonb_typeof(new.data->'role') is distinct from 'string'
      or new.data->>'role' not in ('ela','ele')
    ) then
      raise exception 'Invalid libido role' using errcode = '22023';
    end if;
  end if;

  if new.record_type in ('alert','wellbeing','note') then
    if new.data ? 'date' then
      v_date := new.data->>'date';
      if not private.cc_is_valid_iso_date(v_date) then
        raise exception 'Invalid shared record date' using errcode = '22023';
      end if;
    end if;
    if new.data ? 'time' then
      v_time := new.data->>'time';
      if pg_catalog.jsonb_typeof(new.data->'time') is distinct from 'string'
         or v_time !~ '^([01][0-9]|2[0-3]):[0-5][0-9]$' then
        raise exception 'Invalid shared record time' using errcode = '22023';
      end if;
    end if;
    if new.data ? 'seen' and pg_catalog.jsonb_typeof(new.data->'seen') <> 'boolean' then
      raise exception 'Invalid seen field' using errcode = '22023';
    end if;
  end if;

  return new;
end;
$$;

revoke all on function private.validate_couple_record_payload() from public, anon;

alter table public.couple_records
  drop constraint if exists couple_records_record_type_check;

alter table public.couple_records
  add constraint couple_records_record_type_check
  check (record_type in ('alert','wellbeing','note','idea','mood','cycle_history','libido'));

drop trigger if exists couple_records_validate_payload on public.couple_records;
create trigger couple_records_validate_payload
before insert or update of record_type, data
on public.couple_records
for each row
execute function private.validate_couple_record_payload();

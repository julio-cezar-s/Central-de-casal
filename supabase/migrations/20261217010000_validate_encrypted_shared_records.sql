-- Central de Casal: aceita envelopes cifrados sem quebrar registros legados.
-- RASCUNHO: NÃO APLICAR EM PRODUÇÃO antes dos testes SQL e aprovação explícita.
-- Não altera RLS, grants, triggers de auditoria, consentimento ou registros existentes.
-- record_type permanece na allowlist atual; libido mantém somente data.role em claro
-- para que private.validate_libido_sharing_consent() continue exigindo consentimento.

CREATE OR REPLACE FUNCTION private.validate_couple_record_payload()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare
  v_allowed text[];
  v_key text;
  v_date text;
  v_time text;
begin
  -- Envelope aditivo: mantém record_type e valida somente metadados estritamente necessários.
  -- O conteúdo cifrado é validado criptograficamente no cliente após decrypt; o banco
  -- valida forma, tamanho, época e a categoria externa sem aceitar campos arbitrários.
  if new.data ? 'ciphertext' then
    if new.record_type not in (
      'alert', 'wellbeing', 'note', 'idea', 'mood', 'cycle_history', 'libido'
    )
       or not (new.data ?& array['version','algorithm','epoch','iv','ciphertext'])
       or new.data->'version' is distinct from '1'::jsonb
       or new.data->>'algorithm' is distinct from 'AES-GCM-256'
       or pg_catalog.jsonb_typeof(new.data->'epoch') is distinct from 'number'
       or (new.data->>'epoch') !~ '^[1-9][0-9]{0,9}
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
$function$

       or (new.data->>'epoch')::numeric > 2147483647
       or pg_catalog.jsonb_typeof(new.data->'iv') is distinct from 'string'
       or (new.data->>'iv') !~ '^[A-Za-z0-9_-]{16}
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
$function$

       or pg_catalog.jsonb_typeof(new.data->'ciphertext') is distinct from 'string'
       or pg_catalog.char_length(new.data->>'ciphertext') not between 22 and 349547
       or (new.data->>'ciphertext') !~ '^[A-Za-z0-9_-]+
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
$function$

    then
      raise exception 'Invalid encrypted shared record envelope'
        using errcode = '22023';
    end if;

    if new.record_type = 'libido' then
      if (new.data - array['version','algorithm','epoch','iv','ciphertext','role']) <> '{}'::jsonb
         or pg_catalog.jsonb_typeof(new.data->'role') is distinct from 'string'
         or new.data->>'role' not in ('ela','ele') then
        raise exception 'Invalid encrypted libido envelope metadata'
          using errcode = '22023';
      end if;
    elsif (new.data - array['version','algorithm','epoch','iv','ciphertext']) <> '{}'::jsonb then
      raise exception 'Unsupported field in encrypted shared record envelope'
        using errcode = '22023';
    end if;

    return new;
  end if;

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
$function$
;

comment on function private.validate_couple_record_payload() is
  'Valida payloads legados e envelopes AES-GCM v1; mantém validação de categoria e metadados mínimos. Rascunho de migração encrypted sync.';

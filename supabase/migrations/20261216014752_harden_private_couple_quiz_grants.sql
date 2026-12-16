create or replace function private.cc_is_valid_quiz_questions(p_questions jsonb)
returns boolean
language sql
immutable
set search_path = ''
as $$
  select case
    when pg_catalog.jsonb_typeof(p_questions) <> 'array' then false
    when pg_catalog.jsonb_array_length(p_questions) not between 1 and 15 then false
    else
      not exists (
        select 1 from pg_catalog.jsonb_array_elements(p_questions) as item(value)
        where pg_catalog.jsonb_typeof(item.value) <> 'object'
           or pg_catalog.jsonb_typeof(item.value->'id') <> 'string'
           or pg_catalog.length(item.value->>'id') not between 1 and 64
           or pg_catalog.jsonb_typeof(item.value->'text') <> 'string'
           or pg_catalog.length(pg_catalog.btrim(item.value->>'text')) not between 1 and 300
      )
      and not exists (
        select 1 from pg_catalog.jsonb_array_elements(p_questions) as item(value)
        group by item.value->>'id'
        having pg_catalog.count(*) > 1
      )
  end;
$$;

revoke all on table public.couple_quizzes from anon, authenticated;
revoke all on table public.couple_quiz_answers from anon, authenticated;
grant select, insert on table public.couple_quizzes to authenticated;
grant select, insert, update on table public.couple_quiz_answers to authenticated;
revoke all on function private.cc_is_valid_quiz_questions(jsonb) from public, anon;
grant execute on function private.cc_is_valid_quiz_questions(jsonb) to authenticated;

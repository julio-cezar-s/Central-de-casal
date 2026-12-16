create or replace function private.validate_couple_quiz_answer()
returns trigger language plpgsql set search_path = ''
as $$
declare
  v_questions jsonb;
  v_question jsonb;
  v_question_id text;
  v_answer_count integer;
begin
  select q.questions into v_questions
  from public.couple_quizzes q
  where q.id = new.quiz_id and q.couple_id = new.couple_id
    and q.recipient_id = (select auth.uid());
  if not found then
    raise exception 'Quiz não encontrado para este participante.' using errcode = '42501';
  end if;
  if pg_catalog.jsonb_typeof(new.answers) <> 'object' then
    raise exception 'As respostas precisam estar em formato válido.' using errcode = '22023';
  end if;
  select pg_catalog.count(*) into v_answer_count
  from pg_catalog.jsonb_object_keys(new.answers);
  if v_answer_count <> pg_catalog.jsonb_array_length(v_questions) then
    raise exception 'As respostas não correspondem às perguntas do quiz.' using errcode = '22023';
  end if;
  for v_question in select value from pg_catalog.jsonb_array_elements(v_questions)
  loop
    v_question_id := v_question->>'id';
    if not (new.answers ? v_question_id)
       or pg_catalog.jsonb_typeof(new.answers->v_question_id) <> 'string'
       or pg_catalog.length(new.answers->>v_question_id) > 2000 then
      raise exception 'Preencha cada resposta com até 2000 caracteres.' using errcode = '22023';
    end if;
  end loop;
  new.updated_at := now();
  new.submitted_at := now();
  return new;
end;
$$;

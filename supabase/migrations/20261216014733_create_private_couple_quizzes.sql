create or replace function private.cc_is_valid_quiz_questions(p_questions jsonb)
returns boolean
language sql
immutable
set search_path = ''
as $$
  select case
    when pg_catalog.jsonb_typeof(p_questions) <> 'array' then false
    when pg_catalog.jsonb_array_length(p_questions) not between 1 and 15 then false
    else not exists (
      select 1
      from pg_catalog.jsonb_array_elements(p_questions) as item(value)
      where pg_catalog.jsonb_typeof(item.value) <> 'object'
         or pg_catalog.jsonb_typeof(item.value->'id') <> 'string'
         or pg_catalog.length(item.value->>'id') not between 1 and 64
         or pg_catalog.jsonb_typeof(item.value->'text') <> 'string'
         or pg_catalog.length(pg_catalog.btrim(item.value->>'text')) not between 1 and 300
    )
  end;
$$;
grant execute on function private.cc_is_valid_quiz_questions(jsonb) to authenticated;

create table public.couple_quizzes (
  id uuid primary key default gen_random_uuid(),
  couple_id uuid not null references public.couples(id) on delete cascade,
  created_by uuid not null references auth.users(id) on delete cascade,
  recipient_id uuid not null references auth.users(id) on delete cascade,
  title text not null check (length(btrim(title)) between 1 and 80),
  questions jsonb not null check (private.cc_is_valid_quiz_questions(questions)),
  created_at timestamptz not null default now(),
  unique (id, couple_id),
  check (created_by <> recipient_id)
);
comment on table public.couple_quizzes is
  'Perguntas de quizzes entre participantes; visíveis somente ao criador e ao destinatário ativo.';

create table public.couple_quiz_answers (
  quiz_id uuid primary key,
  couple_id uuid not null,
  responder_id uuid not null references auth.users(id) on delete cascade,
  answers jsonb not null check (jsonb_typeof(answers) = 'object'),
  shared_at timestamptz,
  submitted_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint couple_quiz_answers_quiz_fk
    foreign key (quiz_id, couple_id)
    references public.couple_quizzes(id, couple_id)
    on delete cascade
);
comment on table public.couple_quiz_answers is
  'Respostas privadas por padrão; somente o respondente e, após compartilhamento explícito, o criador do quiz podem ler.';

create index couple_quizzes_couple_created_idx
  on public.couple_quizzes(couple_id, created_at desc);
create index couple_quiz_answers_couple_idx
  on public.couple_quiz_answers(couple_id, updated_at desc);

alter table public.couple_quizzes enable row level security;
alter table public.couple_quiz_answers enable row level security;

grant select, insert on public.couple_quizzes to authenticated;
grant select, insert, update on public.couple_quiz_answers to authenticated;

create policy couple_quizzes_select_participants
on public.couple_quizzes
for select to authenticated
using (
  private.is_active_couple_member(couple_id)
  and (created_by = (select auth.uid()) or recipient_id = (select auth.uid()))
);
create policy couple_quizzes_insert_creator
on public.couple_quizzes
for insert to authenticated
with check (
  created_by = (select auth.uid())
  and recipient_id <> (select auth.uid())
  and private.is_active_couple_member(couple_id)
  and exists (
    select 1 from public.couple_members cm
    where cm.couple_id = couple_quizzes.couple_id
      and cm.user_id = couple_quizzes.recipient_id
      and cm.revoked_at is null
  )
);

create policy couple_quiz_answers_select_private_or_shared
on public.couple_quiz_answers
for select to authenticated
using (
  private.is_active_couple_member(couple_id)
  and (
    responder_id = (select auth.uid())
    or (
      shared_at is not null
      and exists (
        select 1 from public.couple_quizzes q
        where q.id = couple_quiz_answers.quiz_id
          and q.couple_id = couple_quiz_answers.couple_id
          and q.created_by = (select auth.uid())
      )
    )
  )
);
create policy couple_quiz_answers_insert_recipient
on public.couple_quiz_answers
for insert to authenticated
with check (
  responder_id = (select auth.uid())
  and shared_at is null
  and private.is_active_couple_member(couple_id)
  and exists (
    select 1 from public.couple_quizzes q
    where q.id = couple_quiz_answers.quiz_id
      and q.couple_id = couple_quiz_answers.couple_id
      and q.recipient_id = (select auth.uid())
  )
);
create policy couple_quiz_answers_update_owner
on public.couple_quiz_answers
for update to authenticated
using (
  responder_id = (select auth.uid())
  and private.is_active_couple_member(couple_id)
)
with check (
  responder_id = (select auth.uid())
  and private.is_active_couple_member(couple_id)
  and exists (
    select 1 from public.couple_quizzes q
    where q.id = couple_quiz_answers.quiz_id
      and q.couple_id = couple_quiz_answers.couple_id
      and q.recipient_id = (select auth.uid())
  )
);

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
      raise exception 'Preencha cada resposta com até 2000 caracteres.'
        using errcode = '22023';
    end if;
  end loop;
  new.updated_at := now();
  new.submitted_at := now();
  return new;
end;
$$;
create trigger couple_quiz_answers_validate
before insert or update on public.couple_quiz_answers
for each row execute function private.validate_couple_quiz_answer();

alter table public.couple_quizzes replica identity full;
alter table public.couple_quiz_answers replica identity full;
alter publication supabase_realtime add table public.couple_quizzes;
alter publication supabase_realtime add table public.couple_quiz_answers;

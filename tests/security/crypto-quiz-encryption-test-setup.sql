-- Fixture de dados ficticios para testes de envelopes de quiz.
-- O workflow aplica antes o setup de épocas e os drafts de RLS em PostgreSQL 17.
\set ON_ERROR_STOP on

alter table public.couple_quizzes
  add constraint couple_quizzes_id_couple_unique unique (id,couple_id);



grant insert on public.couple_quizzes to authenticated;
grant insert, update on public.couple_quiz_answers to authenticated;

-- Policies de escrita do schema legado, usadas para provar que os triggers
-- bloqueiam somente os novos campos E2E, sem depender de negar a linha por RLS.
create policy couple_quiz_answers_insert_recipient
on public.couple_quiz_answers for insert to authenticated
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
on public.couple_quiz_answers for update to authenticated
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

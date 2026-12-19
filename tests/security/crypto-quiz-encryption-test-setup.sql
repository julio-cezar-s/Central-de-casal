-- Fixture de dados ficticios para testes de envelopes de quiz.
-- O workflow aplica antes o setup de épocas e os drafts de RLS em PostgreSQL 17.
\set ON_ERROR_STOP on

alter table public.couple_quizzes
  add constraint couple_quizzes_id_couple_unique unique (id,couple_id);



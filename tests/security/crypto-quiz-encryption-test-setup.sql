-- Setup isolado: reaproveita o schema minimo de épocas, membership e quizzes.
-- Executar a partir da raiz do repositorio em PostgreSQL 17 descartavel.
\ir crypto-epoch-schema-test-setup.sql

-- A migration real possui esta chave composta; o setup minimo adiciona a mesma.
alter table public.couple_quizzes
  add constraint couple_quizzes_id_couple_unique unique (id,couple_id);

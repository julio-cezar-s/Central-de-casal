create index couple_quiz_answers_quiz_couple_idx
  on public.couple_quiz_answers(quiz_id, couple_id);
create index couple_quiz_answers_responder_idx
  on public.couple_quiz_answers(responder_id);
create index couple_quizzes_created_by_idx
  on public.couple_quizzes(created_by);
create index couple_quizzes_recipient_idx
  on public.couple_quizzes(recipient_id);

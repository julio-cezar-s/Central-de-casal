-- Permite que somente o criador ativo exclua o próprio quiz.
-- As respostas vinculadas são removidas pela FK ON DELETE CASCADE já existente.
create policy couple_quizzes_delete_creator
on public.couple_quizzes
for delete
to authenticated
using (
  created_by = (select auth.uid())
  and private.is_active_couple_member(couple_id)
);

grant delete on table public.couple_quizzes to authenticated;

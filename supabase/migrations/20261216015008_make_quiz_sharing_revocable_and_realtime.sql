alter table public.couple_quizzes
  add column answers_shared_at timestamptz;

grant update on public.couple_quizzes to authenticated;

create policy couple_quizzes_update_recipient_share
on public.couple_quizzes
for update to authenticated
using (
  recipient_id = (select auth.uid())
  and private.is_active_couple_member(couple_id)
)
with check (
  recipient_id = (select auth.uid())
  and private.is_active_couple_member(couple_id)
);

create or replace function private.guard_couple_quiz_share_update()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if (select auth.uid()) is distinct from old.recipient_id
     or new.id is distinct from old.id
     or new.couple_id is distinct from old.couple_id
     or new.created_by is distinct from old.created_by
     or new.recipient_id is distinct from old.recipient_id
     or new.title is distinct from old.title
     or new.questions is distinct from old.questions
     or new.created_at is distinct from old.created_at then
    raise exception 'Somente o destinatário pode alterar a escolha de compartilhamento.'
      using errcode = '42501';
  end if;
  return new;
end;
$$;

create trigger couple_quizzes_guard_share_update
before update on public.couple_quizzes
for each row execute function private.guard_couple_quiz_share_update();

drop policy couple_quiz_answers_select_private_or_shared
on public.couple_quiz_answers;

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
          and q.answers_shared_at is not null
      )
    )
  )
);

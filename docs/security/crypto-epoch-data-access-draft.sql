-- RASCUNHO: NAO APLICAR EM PRODUCAO.
-- Substitui somente policies de LEITURA por autorizacao vinculada a epoca.
-- Exige crypto-epoch-schema-draft.sql aplicado antes.
-- Nao faz backfill, nao cifra conteudo e nao altera policies de escrita.
-- Linhas com crypto_epoch NULL deixam de ser visiveis apos este cutover.
-- A aplicacao real deve ocorrer somente depois do backfill completo e revisado.

create or replace function private.cc_can_read_crypto_epoch(
  p_couple_id uuid,
  p_epoch integer
) returns boolean
language sql
stable
security definer
set search_path = ''
as $function$
  select exists (
    select 1
    from public.couple_crypto_epochs e
    join public.couple_crypto_epoch_members em
      on em.couple_id = e.couple_id
     and em.epoch = e.epoch
    join public.couple_members cm
      on cm.couple_id = em.couple_id
     and cm.user_id = em.user_id
     and cm.joined_at = em.member_joined_at
    join public.couples c on c.id = cm.couple_id
    where e.couple_id = p_couple_id
      and e.epoch = p_epoch
      and e.status in ('active','rotation_required','retired')
      and em.user_id = (select auth.uid())
      and cm.revoked_at is null
      and c.status = 'active'
  );
$function$;

revoke all on function private.cc_can_read_crypto_epoch(uuid,integer)
  from public, anon;
grant execute on function private.cc_can_read_crypto_epoch(uuid,integer)
  to authenticated;

alter table public.couple_records
  add column crypto_epoch integer;

alter table public.couple_records
  add constraint couple_records_crypto_epoch_positive
  check (crypto_epoch is null or crypto_epoch > 0);

alter table public.couple_records
  add constraint couple_records_crypto_epoch_fk
  foreign key (couple_id,crypto_epoch)
  references public.couple_crypto_epochs(couple_id,epoch)
  on delete restrict;

create index couple_records_crypto_epoch_idx
  on public.couple_records(couple_id,crypto_epoch);

drop policy if exists couple_records_select_for_members
  on public.couple_records;

create policy couple_records_select_by_crypto_epoch
  on public.couple_records
  for select to authenticated
  using (
    crypto_epoch is not null
    and (select private.cc_can_read_crypto_epoch(couple_id,crypto_epoch))
  );

alter table public.couple_quizzes
  add column crypto_epoch integer;

alter table public.couple_quizzes
  add constraint couple_quizzes_crypto_epoch_positive
  check (crypto_epoch is null or crypto_epoch > 0);

alter table public.couple_quizzes
  add constraint couple_quizzes_crypto_epoch_fk
  foreign key (couple_id,crypto_epoch)
  references public.couple_crypto_epochs(couple_id,epoch)
  on delete restrict;

create index couple_quizzes_crypto_epoch_idx
  on public.couple_quizzes(couple_id,crypto_epoch);

drop policy if exists couple_quizzes_select_participants
  on public.couple_quizzes;

create policy couple_quizzes_select_by_crypto_epoch
  on public.couple_quizzes
  for select to authenticated
  using (
    crypto_epoch is not null
    and (select private.cc_can_read_crypto_epoch(couple_id,crypto_epoch))
    and (
      created_by = (select auth.uid())
      or recipient_id = (select auth.uid())
    )
  );

alter table public.couple_quiz_answers
  add column crypto_epoch integer;

alter table public.couple_quiz_answers
  add constraint couple_quiz_answers_crypto_epoch_positive
  check (crypto_epoch is null or crypto_epoch > 0);

alter table public.couple_quiz_answers
  add constraint couple_quiz_answers_crypto_epoch_fk
  foreign key (couple_id,crypto_epoch)
  references public.couple_crypto_epochs(couple_id,epoch)
  on delete restrict;

create index couple_quiz_answers_crypto_epoch_idx
  on public.couple_quiz_answers(couple_id,crypto_epoch);

drop policy if exists couple_quiz_answers_select_private_or_shared
  on public.couple_quiz_answers;

create policy couple_quiz_answers_select_by_crypto_epoch
  on public.couple_quiz_answers
  for select to authenticated
  using (
    crypto_epoch is not null
    and (select private.cc_can_read_crypto_epoch(couple_id,crypto_epoch))
    and (
      responder_id = (select auth.uid())
      or (
        shared_at is not null
        and exists (
          select 1
          from public.couple_quizzes q
          where q.id = couple_quiz_answers.quiz_id
            and q.couple_id = couple_quiz_answers.couple_id
            and q.crypto_epoch = couple_quiz_answers.crypto_epoch
            and q.created_by = (select auth.uid())
            and q.answers_shared_at is not null
        )
      )
    )
  );

comment on function private.cc_can_read_crypto_epoch(uuid,integer) is
  'Autoriza leitura somente para membro ativo cuja geracao joined_at pertence ao snapshot da epoca. Epocas pending nao sao legiveis.';

comment on column public.couple_records.crypto_epoch is
  'Epoca que protege o registro. NULL e intencionalmente invisivel apos o cutover de RLS.';

comment on column public.couple_quizzes.crypto_epoch is
  'Epoca de acesso ao conteudo do quiz; NULL e invisivel apos o cutover de RLS.';

comment on column public.couple_quiz_answers.crypto_epoch is
  'Epoca de acesso a resposta, alem da regra de privacidade/compartilhamento.';

-- RASCUNHO DE SCHEMA: NAO APLICAR DIRETAMENTE EM PRODUCAO.
-- Baseado na estrutura inspecionada em 2026-12-17.
-- ATENCAO: este schema sozinho NAO bloqueia a leitura de couple_records ou quizzes.
-- As policies atuais dessas tabelas ainda autorizam membros relacionais ativos.
-- Nao aplicar este rascunho isoladamente. A futura migration precisa substituir
-- essas policies e validar a epoca no servidor, na mesma entrega que criptografa
-- os payloads. Reentrada continua podendo ler registros legados ate essa etapa.
-- Depende de public.couples, public.couple_members e auth.uid().
-- Este artefato cria apenas tabelas auxiliares; NAO altera couple_records,
-- quizzes, leave_couple(), review_couple_invite_request() nem ativa a sincronizacao.
--
-- CONTRATO DE INTEGRACAO FUTURA:
-- 1. leave_couple() e review_couple_invite_request() devem chamar
--    private.cc_mark_crypto_rotation() dentro da mesma transacao, depois da
--    alteracao de membership, mantendo advisory lock + couples FOR UPDATE.
-- 2. begin_couple_crypto_epoch() tira snapshot de user_id + joined_at dos
--    membros ativos. joined_at funciona como geracao de membership porque
--    review_couple_invite_request() reativa a linha historica atualizando joined_at.
-- 3. Apos saida/reentrada, o snapshot antigo nao corresponde ao joined_at atual:
--    o usuario revogado/reativado nao le envelopes/chaves da epoca anterior.
-- 4. A confirmacao e mutua: cada participante confirma a fingerprint do outro.
--    Em epoca solo, nao ha confirmacao de terceiro; o envelope e auto-protegido.
-- 5. activate_couple_crypto_epoch() apenas marca KEYS_READY. sync_enabled permanece
--    false. Ainda faltara migrar registros/quizzes, instalar validadores de epoch
--    e integrar a rotacao de dados antes de qualquer sincronizacao cifrada.
--
-- Chaves: o servidor recebe apenas JWKs publicas e envelopes AES-GCM.
-- Nao recebe DEK, chave privada ECDH, senha ou plaintext.

create table public.couple_crypto_epochs (
  couple_id uuid not null references public.couples(id) on delete restrict,
  epoch integer not null check (epoch > 0),
  status text not null check (status in ('pending','active','rotation_required','retired')),
  reason text not null check (reason in ('initial','member_left','member_joined','manual')),
  created_by uuid not null references auth.users(id) on delete restrict,
  created_at timestamptz not null default pg_catalog.now(),
  activated_at timestamptz,
  primary key (couple_id, epoch),
  check ((status = 'active') = (activated_at is not null) or status = 'rotation_required' or status = 'retired')
);

create unique index couple_crypto_epochs_one_active
  on public.couple_crypto_epochs(couple_id)
  where status = 'active';

create unique index couple_crypto_epochs_one_pending
  on public.couple_crypto_epochs(couple_id)
  where status = 'pending';

create table public.couple_crypto_state (
  couple_id uuid primary key references public.couples(id) on delete restrict,
  current_epoch integer,
  pending_epoch integer,
  status text not null default 'uninitialized'
    check (status in ('uninitialized','rotation_required','join_pending','preparing','keys_ready')),
  sync_enabled boolean not null default false check (sync_enabled = false),
  updated_at timestamptz not null default pg_catalog.now(),
  foreign key (couple_id, current_epoch)
    references public.couple_crypto_epochs(couple_id, epoch) on delete restrict,
  foreign key (couple_id, pending_epoch)
    references public.couple_crypto_epochs(couple_id, epoch) on delete restrict,
  check ((status = 'preparing') = (pending_epoch is not null))
);

insert into public.couple_crypto_state(couple_id)
select c.id from public.couples c
on conflict (couple_id) do nothing;

create table public.couple_crypto_epoch_members (
  couple_id uuid not null,
  epoch integer not null,
  user_id uuid not null,
  member_slot smallint not null check (member_slot in (1,2)),
  member_joined_at timestamptz not null,
  created_at timestamptz not null default pg_catalog.now(),
  primary key (couple_id, epoch, user_id),
  foreign key (couple_id, epoch)
    references public.couple_crypto_epochs(couple_id, epoch) on delete restrict,
  foreign key (couple_id, user_id)
    references public.couple_members(couple_id, user_id) on delete restrict
);

create table public.couple_crypto_epoch_public_keys (
  couple_id uuid not null,
  epoch integer not null,
  user_id uuid not null,
  key_version smallint not null default 1 check (key_version = 1),
  curve text not null default 'P-256' check (curve = 'P-256'),
  public_key jsonb not null,
  fingerprint char(64) not null check (
    pg_catalog.length(fingerprint::text) = 64
    and pg_catalog.translate(fingerprint::text,'0123456789ABCDEF','') = ''
  ),
  created_at timestamptz not null default pg_catalog.now(),
  primary key (couple_id, epoch, user_id),
  unique (couple_id, epoch, user_id, key_version),
  unique (couple_id, epoch, user_id, fingerprint),
  unique (couple_id, user_id, fingerprint),
  foreign key (couple_id, epoch, user_id)
    references public.couple_crypto_epoch_members(couple_id, epoch, user_id) on delete restrict,
  check (
    case when pg_catalog.jsonb_typeof(public_key) = 'object' then
      (public_key - array['kty','crv','x','y']) = '{}'::jsonb
      and public_key ?& array['kty','crv','x','y']
      and public_key ->> 'kty' = 'EC'
      and public_key ->> 'crv' = 'P-256'
      and pg_catalog.length(public_key ->> 'x') = 43
      and pg_catalog.translate(public_key ->> 'x','ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','') = ''
      and pg_catalog.length(public_key ->> 'y') = 43
      and pg_catalog.translate(public_key ->> 'y','ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','') = ''
    else false end
  )
);

create table public.couple_crypto_epoch_key_envelopes (
  couple_id uuid not null,
  epoch integer not null,
  recipient_user_id uuid not null,
  created_by uuid not null,
  sender_key_version smallint not null default 1,
  recipient_key_version smallint not null default 1,
  envelope jsonb not null,
  created_at timestamptz not null default pg_catalog.now(),
  primary key (couple_id, epoch, recipient_user_id),
  foreign key (couple_id, epoch, recipient_user_id)
    references public.couple_crypto_epoch_members(couple_id, epoch, user_id) on delete restrict,
  foreign key (couple_id, epoch, created_by)
    references public.couple_crypto_epoch_members(couple_id, epoch, user_id) on delete restrict,
  foreign key (couple_id, epoch, created_by, sender_key_version)
    references public.couple_crypto_epoch_public_keys(couple_id, epoch, user_id, key_version) on delete restrict,
  foreign key (couple_id, epoch, recipient_user_id, recipient_key_version)
    references public.couple_crypto_epoch_public_keys(couple_id, epoch, user_id, key_version) on delete restrict,
  check (
    case when pg_catalog.jsonb_typeof(envelope) = 'object' then
      (envelope - array['version','algorithm','kdf','iv','ciphertext']) = '{}'::jsonb
      and envelope ?& array['version','algorithm','kdf','iv','ciphertext']
      and envelope ->> 'version' = '1'
      and envelope ->> 'algorithm' = 'AES-GCM-256'
      and envelope ->> 'kdf' = 'ECDH-HKDF-SHA256'
      and pg_catalog.length(envelope ->> 'iv') = 16
      and pg_catalog.translate(envelope ->> 'iv','ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','') = ''
      and pg_catalog.length(envelope ->> 'ciphertext') between 22 and 349547
      and pg_catalog.translate(envelope ->> 'ciphertext','ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','') = ''
    else false end
  )
);

create table public.couple_crypto_epoch_fingerprint_confirmations (
  couple_id uuid not null,
  epoch integer not null,
  confirmer_user_id uuid not null,
  subject_user_id uuid not null,
  fingerprint char(64) not null check (
    pg_catalog.length(fingerprint::text) = 64
    and pg_catalog.translate(fingerprint::text,'0123456789ABCDEF','') = ''
  ),
  confirmed_at timestamptz not null default pg_catalog.now(),
  primary key (couple_id, epoch, confirmer_user_id, subject_user_id),
  check (confirmer_user_id <> subject_user_id),
  foreign key (couple_id, epoch, confirmer_user_id)
    references public.couple_crypto_epoch_members(couple_id, epoch, user_id) on delete restrict,
  foreign key (couple_id, epoch, subject_user_id, fingerprint)
    references public.couple_crypto_epoch_public_keys(couple_id, epoch, user_id, fingerprint) on delete restrict
);

-- Membership check for RLS. The joined_at equality is essential: the existing
-- invitation flow reactivates a historical couple_members row on rejoin.
create or replace function private.cc_is_crypto_epoch_member(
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
    from public.couple_crypto_epoch_members em
    join public.couple_members cm
      on cm.couple_id = em.couple_id
     and cm.user_id = em.user_id
     and cm.joined_at = em.member_joined_at
    join public.couples c on c.id = cm.couple_id
    where em.couple_id = p_couple_id
      and em.epoch = p_epoch
      and em.user_id = (select auth.uid())
      and cm.revoked_at is null
      and c.status = 'active'
  );
$function$;

-- Called only inside the existing leave/review transaction in the future.
create or replace function private.cc_mark_crypto_rotation(
  p_couple_id uuid,
  p_reason text
) returns void
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_status text;
begin
  if p_couple_id is null or p_reason not in ('member_left','member_joined','manual') then
    raise exception 'invalid_crypto_rotation_request' using errcode = '22023';
  end if;

  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(p_couple_id::text, 0)
  );

  perform 1 from public.couples c
   where c.id = p_couple_id and c.status = 'active'
   for update;
  if not found then
    raise exception 'couple_unavailable' using errcode = 'P0002';
  end if;

  select s.status into v_status
    from public.couple_crypto_state s
   where s.couple_id = p_couple_id
   for update;

  if not found then
    raise exception 'crypto_state_missing' using errcode = 'P0002';
  end if;

  update public.couple_crypto_epochs
     set status = 'rotation_required'
   where couple_id = p_couple_id
     and status in ('active','pending');

  update public.couple_crypto_state
     set status = case when p_reason = 'member_joined'
                       then 'join_pending' else 'rotation_required' end,
         pending_epoch = null,
         updated_at = pg_catalog.now()
   where couple_id = p_couple_id;
end;
$function$;

create or replace function public.begin_couple_crypto_epoch(
  p_couple_id uuid,
  p_reason text
) returns integer
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_actor uuid := (select auth.uid());
  v_next_epoch integer;
  v_member_count integer;
  v_state public.couple_crypto_state%rowtype;
begin
  if v_actor is null then
    raise exception 'authentication_required' using errcode = '28000';
  end if;
  if p_reason not in ('initial','member_left','member_joined','manual') then
    raise exception 'invalid_epoch_reason' using errcode = '22023';
  end if;

  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(p_couple_id::text, 0)
  );

  perform 1 from public.couples c
   where c.id = p_couple_id and c.status = 'active'
   for update;
  if not found then
    raise exception 'couple_unavailable' using errcode = 'P0002';
  end if;

  if not exists (
    select 1 from public.couple_members cm
    where cm.couple_id = p_couple_id
      and cm.user_id = v_actor
      and cm.revoked_at is null
  ) then
    raise exception 'not_active_member' using errcode = '42501';
  end if;

  select * into v_state
    from public.couple_crypto_state s
   where s.couple_id = p_couple_id
   for update;
  if not found then
    raise exception 'crypto_state_missing' using errcode = 'P0002';
  end if;

  if v_state.status not in ('uninitialized','rotation_required','join_pending') then
    raise exception 'crypto_epoch_transition_not_allowed' using errcode = '55000';
  end if;
  if (v_state.status = 'uninitialized' and p_reason <> 'initial')
     or (v_state.status = 'rotation_required' and p_reason not in ('member_left','manual'))
     or (v_state.status = 'join_pending' and p_reason not in ('member_joined','manual')) then
    raise exception 'epoch_reason_does_not_match_crypto_state' using errcode = '22023';
  end if;

  select pg_catalog.count(*) into v_member_count
    from public.couple_members cm
   where cm.couple_id = p_couple_id and cm.revoked_at is null;
  if v_member_count not between 1 and 2 then
    raise exception 'invalid_active_member_count' using errcode = '23514';
  end if;

  select coalesce(pg_catalog.max(e.epoch), 0) + 1
    into v_next_epoch
    from public.couple_crypto_epochs e
   where e.couple_id = p_couple_id;

  insert into public.couple_crypto_epochs(couple_id,epoch,status,reason,created_by)
  values (p_couple_id,v_next_epoch,'pending',p_reason,v_actor);

  insert into public.couple_crypto_epoch_members(
    couple_id,epoch,user_id,member_slot,member_joined_at
  )
  select p_couple_id,v_next_epoch,cm.user_id,cm.slot,cm.joined_at
    from public.couple_members cm
   where cm.couple_id = p_couple_id and cm.revoked_at is null
   order by cm.slot;

  update public.couple_crypto_state
     set status = 'preparing',
         pending_epoch = v_next_epoch,
         updated_at = pg_catalog.now()
   where couple_id = p_couple_id;

  return v_next_epoch;
end;
$function$;

create or replace function public.activate_couple_crypto_epoch(
  p_couple_id uuid,
  p_epoch integer
) returns void
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_actor uuid := (select auth.uid());
  v_snapshot_count integer;
  v_active_count integer;
  v_key_count integer;
  v_envelope_count integer;
  v_confirmation_count integer;
begin
  if v_actor is null then
    raise exception 'authentication_required' using errcode = '28000';
  end if;

  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(p_couple_id::text, 0)
  );
  perform 1 from public.couples c
   where c.id = p_couple_id and c.status = 'active'
   for update;
  if not found then
    raise exception 'couple_unavailable' using errcode = 'P0002';
  end if;

  if not private.cc_is_crypto_epoch_member(p_couple_id,p_epoch) then
    raise exception 'not_epoch_member' using errcode = '42501';
  end if;

  perform 1 from public.couple_crypto_state s
   where s.couple_id = p_couple_id and s.pending_epoch = p_epoch
     and s.status = 'preparing'
   for update;
  if not found then
    raise exception 'epoch_not_pending' using errcode = '55000';
  end if;

  select pg_catalog.count(*) into v_snapshot_count
    from public.couple_crypto_epoch_members em
   where em.couple_id = p_couple_id and em.epoch = p_epoch;

  select pg_catalog.count(*) into v_active_count
    from public.couple_members cm
   where cm.couple_id = p_couple_id and cm.revoked_at is null;

  if v_snapshot_count = 0 or v_snapshot_count <> v_active_count
     or exists (
       select 1
       from public.couple_crypto_epoch_members em
       left join public.couple_members cm
         on cm.couple_id = em.couple_id
        and cm.user_id = em.user_id
        and cm.joined_at = em.member_joined_at
        and cm.revoked_at is null
       where em.couple_id = p_couple_id and em.epoch = p_epoch
         and cm.user_id is null
     )
     or exists (
       select 1 from public.couple_members cm
       where cm.couple_id = p_couple_id and cm.revoked_at is null
         and not exists (
           select 1 from public.couple_crypto_epoch_members em
           where em.couple_id = cm.couple_id and em.epoch = p_epoch
             and em.user_id = cm.user_id and em.member_joined_at = cm.joined_at
         )
     ) then
    raise exception 'membership_changed_during_epoch_setup' using errcode = '40001';
  end if;

  select pg_catalog.count(*) into v_key_count
    from public.couple_crypto_epoch_public_keys k
   where k.couple_id = p_couple_id and k.epoch = p_epoch;
  select pg_catalog.count(*) into v_envelope_count
    from public.couple_crypto_epoch_key_envelopes e
   where e.couple_id = p_couple_id and e.epoch = p_epoch;

  if v_key_count <> v_snapshot_count or v_envelope_count <> v_snapshot_count then
    raise exception 'missing_public_key_or_dek_envelope' using errcode = '23514';
  end if;

  if v_snapshot_count = 1 then
    if exists (
      select 1 from public.couple_crypto_epoch_key_envelopes e
      where e.couple_id = p_couple_id and e.epoch = p_epoch
        and e.created_by <> e.recipient_user_id
    ) then
      raise exception 'invalid_solo_epoch_envelope' using errcode = '23514';
    end if;
    if exists (
      select 1 from public.couple_crypto_epoch_fingerprint_confirmations f
      where f.couple_id = p_couple_id and f.epoch = p_epoch
    ) then
      raise exception 'unexpected_solo_fingerprint_confirmation' using errcode = '23514';
    end if;
  elsif v_snapshot_count = 2 then
    select pg_catalog.count(*) into v_confirmation_count
      from public.couple_crypto_epoch_fingerprint_confirmations f
     where f.couple_id = p_couple_id and f.epoch = p_epoch;

    if v_confirmation_count <> 2
       or exists (
         select 1
         from public.couple_crypto_epoch_members a
         cross join public.couple_crypto_epoch_members b
         where a.couple_id = p_couple_id and a.epoch = p_epoch
           and b.couple_id = a.couple_id and b.epoch = a.epoch
           and a.user_id <> b.user_id
           and not exists (
             select 1 from public.couple_crypto_epoch_fingerprint_confirmations f
             where f.couple_id = a.couple_id and f.epoch = a.epoch
               and f.confirmer_user_id = a.user_id
               and f.subject_user_id = b.user_id
           )
       )
       or exists (
         select 1 from public.couple_crypto_epoch_key_envelopes e
         where e.couple_id = p_couple_id and e.epoch = p_epoch
           and e.created_by = e.recipient_user_id
       ) then
      raise exception 'mutual_fingerprint_confirmation_required' using errcode = '23514';
    end if;
  else
    raise exception 'unsupported_epoch_member_count' using errcode = '23514';
  end if;

  update public.couple_crypto_epochs
     set status = 'retired'
   where couple_id = p_couple_id and status in ('active','rotation_required');

  update public.couple_crypto_epochs
     set status = 'active', activated_at = pg_catalog.now()
   where couple_id = p_couple_id and epoch = p_epoch and status = 'pending';

  update public.couple_crypto_state
     set current_epoch = p_epoch,
         pending_epoch = null,
         status = 'keys_ready',
         sync_enabled = false,
         updated_at = pg_catalog.now()
   where couple_id = p_couple_id;
end;
$function$;

-- State row for couples created after this draft is applied.
create or replace function private.cc_init_crypto_state()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
begin
  insert into public.couple_crypto_state(couple_id)
  values (new.id)
  on conflict (couple_id) do nothing;
  return new;
end;
$function$;

create trigger couples_init_crypto_state
after insert on public.couples
for each row execute function private.cc_init_crypto_state();

alter table public.couple_crypto_state enable row level security;
alter table public.couple_crypto_epochs enable row level security;
alter table public.couple_crypto_epoch_members enable row level security;
alter table public.couple_crypto_epoch_public_keys enable row level security;
alter table public.couple_crypto_epoch_key_envelopes enable row level security;
alter table public.couple_crypto_epoch_fingerprint_confirmations enable row level security;

revoke all on table public.couple_crypto_state,
  public.couple_crypto_epochs,
  public.couple_crypto_epoch_members,
  public.couple_crypto_epoch_public_keys,
  public.couple_crypto_epoch_key_envelopes,
  public.couple_crypto_epoch_fingerprint_confirmations
from public, anon, authenticated, service_role;

grant select on public.couple_crypto_state,
  public.couple_crypto_epochs,
  public.couple_crypto_epoch_members
to authenticated;

grant select, insert on public.couple_crypto_epoch_public_keys,
  public.couple_crypto_epoch_key_envelopes,
  public.couple_crypto_epoch_fingerprint_confirmations
to authenticated;

grant usage on schema private to authenticated;
revoke all on function private.cc_is_crypto_epoch_member(uuid,integer) from public, anon;
grant execute on function private.cc_is_crypto_epoch_member(uuid,integer) to authenticated;
revoke all on function private.cc_mark_crypto_rotation(uuid,text) from public, anon, authenticated;
revoke all on function private.cc_init_crypto_state() from public, anon, authenticated;

revoke all on function public.begin_couple_crypto_epoch(uuid,text) from public, anon;
grant execute on function public.begin_couple_crypto_epoch(uuid,text) to authenticated;
revoke all on function public.activate_couple_crypto_epoch(uuid,integer) from public, anon;
grant execute on function public.activate_couple_crypto_epoch(uuid,integer) to authenticated;

create policy couple_crypto_state_select_active_member
  on public.couple_crypto_state for select to authenticated
  using ((select private.is_active_couple_member(couple_id)));

create policy couple_crypto_epochs_select_epoch_members
  on public.couple_crypto_epochs for select to authenticated
  using ((select private.cc_is_crypto_epoch_member(couple_id,epoch)));

create policy couple_crypto_epoch_members_select_epoch_members
  on public.couple_crypto_epoch_members for select to authenticated
  using ((select private.cc_is_crypto_epoch_member(couple_id,epoch)));

create policy couple_crypto_epoch_public_keys_select_epoch_members
  on public.couple_crypto_epoch_public_keys for select to authenticated
  using ((select private.cc_is_crypto_epoch_member(couple_id,epoch)));

create policy couple_crypto_epoch_public_keys_insert_own_pending
  on public.couple_crypto_epoch_public_keys for insert to authenticated
  with check (
    user_id = (select auth.uid())
    and (select private.cc_is_crypto_epoch_member(couple_id,epoch))
    and exists (
      select 1 from public.couple_crypto_epochs e
      where e.couple_id = couple_crypto_epoch_public_keys.couple_id
        and e.epoch = couple_crypto_epoch_public_keys.epoch
        and e.status = 'pending'
    )
  );

create policy couple_crypto_epoch_key_envelopes_select_recipient
  on public.couple_crypto_epoch_key_envelopes for select to authenticated
  using (
    recipient_user_id = (select auth.uid())
    and (select private.cc_is_crypto_epoch_member(couple_id,epoch))
  );

create policy couple_crypto_epoch_key_envelopes_insert_peer_or_solo
  on public.couple_crypto_epoch_key_envelopes for insert to authenticated
  with check (
    created_by = (select auth.uid())
    and (select private.cc_is_crypto_epoch_member(couple_id,epoch))
    and exists (
      select 1 from public.couple_crypto_epoch_members em
      where em.couple_id = couple_crypto_epoch_key_envelopes.couple_id
        and em.epoch = couple_crypto_epoch_key_envelopes.epoch
        and em.user_id = couple_crypto_epoch_key_envelopes.recipient_user_id
    )
    and exists (
      select 1 from public.couple_crypto_epochs e
      where e.couple_id = couple_crypto_epoch_key_envelopes.couple_id
        and e.epoch = couple_crypto_epoch_key_envelopes.epoch
        and e.status = 'pending'
    )
    and (
      (
        recipient_user_id <> (select auth.uid())
        and exists (
          select 1 from public.couple_crypto_epoch_fingerprint_confirmations f
          where f.couple_id = couple_crypto_epoch_key_envelopes.couple_id
            and f.epoch = couple_crypto_epoch_key_envelopes.epoch
            and f.confirmer_user_id = (select auth.uid())
            and f.subject_user_id = couple_crypto_epoch_key_envelopes.recipient_user_id
        )
      )
      or
      (
        recipient_user_id = (select auth.uid())
        and (select pg_catalog.count(*) from public.couple_crypto_epoch_members em
             where em.couple_id = couple_crypto_epoch_key_envelopes.couple_id
               and em.epoch = couple_crypto_epoch_key_envelopes.epoch) = 1
      )
    )
  );

create policy couple_crypto_fingerprint_select_members
  on public.couple_crypto_epoch_fingerprint_confirmations for select to authenticated
  using ((select private.cc_is_crypto_epoch_member(couple_id,epoch)));

create policy couple_crypto_epoch_fingerprint_confirmations_insert_own_peer
  on public.couple_crypto_epoch_fingerprint_confirmations for insert to authenticated
  with check (
    confirmer_user_id = (select auth.uid())
    and subject_user_id <> (select auth.uid())
    and (select private.cc_is_crypto_epoch_member(couple_id,epoch))
    and exists (
      select 1 from public.couple_crypto_epoch_public_keys k
      where k.couple_id = couple_crypto_epoch_fingerprint_confirmations.couple_id
        and k.epoch = couple_crypto_epoch_fingerprint_confirmations.epoch
        and k.user_id = couple_crypto_epoch_fingerprint_confirmations.subject_user_id
        and k.fingerprint = couple_crypto_epoch_fingerprint_confirmations.fingerprint
    )
    and exists (
      select 1 from public.couple_crypto_epochs e
      where e.couple_id = couple_crypto_epoch_fingerprint_confirmations.couple_id
        and e.epoch = couple_crypto_epoch_fingerprint_confirmations.epoch
        and e.status = 'pending'
    )
  );

comment on table public.couple_crypto_epochs is
  'Draft E2E key epochs. Active means key envelopes are ready, not that record sync is enabled.';
comment on table public.couple_crypto_epoch_key_envelopes is
  'Draft per-recipient encrypted epoch DEK envelopes; SELECT is recipient-only.';
comment on table public.couple_crypto_epoch_fingerprint_confirmations is
  'Draft mutual peer fingerprint confirmations; never accepts a client-supplied confirmed boolean.';
comment on column public.couple_crypto_state.sync_enabled is
  'Intentionally constrained false until encrypted records and quiz migrations are implemented and verified.';

      and pg_catalog.length(envelope ->> 'ciphertext') between 22 and 349547
    else false end
  )
);

create table public.couple_crypto_epoch_fingerprint_confirmations (
  couple_id uuid not null,
  epoch integer not null,
  confirmer_user_id uuid not null,
  subject_user_id uuid not null,
  fingerprint char(64) not null check (
    pg_catalog.length(fingerprint::text) = 64
    and pg_catalog.translate(fingerprint::text,'0123456789ABCDEF','') = ''
  ),
  confirmed_at timestamptz not null default pg_catalog.now(),
  primary key (couple_id, epoch, confirmer_user_id, subject_user_id),
  check (confirmer_user_id <> subject_user_id),
  foreign key (couple_id, epoch, confirmer_user_id)
    references public.couple_crypto_epoch_members(couple_id, epoch, user_id) on delete restrict,
  foreign key (couple_id, epoch, subject_user_id, fingerprint)
    references public.couple_crypto_epoch_public_keys(couple_id, epoch, user_id, fingerprint) on delete restrict
);

-- Membership check for RLS. The joined_at equality is essential: the existing
-- invitation flow reactivates a historical couple_members row on rejoin.
create or replace function private.cc_is_crypto_epoch_member(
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
    from public.couple_crypto_epoch_members em
    join public.couple_members cm
      on cm.couple_id = em.couple_id
     and cm.user_id = em.user_id
     and cm.joined_at = em.member_joined_at
    join public.couples c on c.id = cm.couple_id
    where em.couple_id = p_couple_id
      and em.epoch = p_epoch
      and em.user_id = (select auth.uid())
      and cm.revoked_at is null
      and c.status = 'active'
  );
$function$;

-- Called only inside the existing leave/review transaction in the future.
create or replace function private.cc_mark_crypto_rotation(
  p_couple_id uuid,
  p_reason text
) returns void
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_status text;
begin
  if p_couple_id is null or p_reason not in ('member_left','member_joined','manual') then
    raise exception 'invalid_crypto_rotation_request' using errcode = '22023';
  end if;

  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(p_couple_id::text, 0)
  );

  perform 1 from public.couples c
   where c.id = p_couple_id and c.status = 'active'
   for update;
  if not found then
    raise exception 'couple_unavailable' using errcode = 'P0002';
  end if;

  select s.status into v_status
    from public.couple_crypto_state s
   where s.couple_id = p_couple_id
   for update;

  if not found then
    raise exception 'crypto_state_missing' using errcode = 'P0002';
  end if;

  update public.couple_crypto_epochs
     set status = 'rotation_required'
   where couple_id = p_couple_id
     and status in ('active','pending');

  update public.couple_crypto_state
     set status = case when p_reason = 'member_joined'
                       then 'join_pending' else 'rotation_required' end,
         pending_epoch = null,
         updated_at = pg_catalog.now()
   where couple_id = p_couple_id;
end;
$function$;

create or replace function public.begin_couple_crypto_epoch(
  p_couple_id uuid,
  p_reason text
) returns integer
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_actor uuid := (select auth.uid());
  v_next_epoch integer;
  v_member_count integer;
  v_state public.couple_crypto_state%rowtype;
begin
  if v_actor is null then
    raise exception 'authentication_required' using errcode = '28000';
  end if;
  if p_reason not in ('initial','member_left','member_joined','manual') then
    raise exception 'invalid_epoch_reason' using errcode = '22023';
  end if;

  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(p_couple_id::text, 0)
  );

  perform 1 from public.couples c
   where c.id = p_couple_id and c.status = 'active'
   for update;
  if not found then
    raise exception 'couple_unavailable' using errcode = 'P0002';
  end if;

  if not exists (
    select 1 from public.couple_members cm
    where cm.couple_id = p_couple_id
      and cm.user_id = v_actor
      and cm.revoked_at is null
  ) then
    raise exception 'not_active_member' using errcode = '42501';
  end if;

  select * into v_state
    from public.couple_crypto_state s
   where s.couple_id = p_couple_id
   for update;
  if not found then
    raise exception 'crypto_state_missing' using errcode = 'P0002';
  end if;

  if v_state.status not in ('uninitialized','rotation_required','join_pending') then
    raise exception 'crypto_epoch_transition_not_allowed' using errcode = '55000';
  end if;
  if (v_state.status = 'uninitialized' and p_reason <> 'initial')
     or (v_state.status = 'rotation_required' and p_reason not in ('member_left','manual'))
     or (v_state.status = 'join_pending' and p_reason not in ('member_joined','manual')) then
    raise exception 'epoch_reason_does_not_match_crypto_state' using errcode = '22023';
  end if;

  select pg_catalog.count(*) into v_member_count
    from public.couple_members cm
   where cm.couple_id = p_couple_id and cm.revoked_at is null;
  if v_member_count not between 1 and 2 then
    raise exception 'invalid_active_member_count' using errcode = '23514';
  end if;

  select coalesce(pg_catalog.max(e.epoch), 0) + 1
    into v_next_epoch
    from public.couple_crypto_epochs e
   where e.couple_id = p_couple_id;

  insert into public.couple_crypto_epochs(couple_id,epoch,status,reason,created_by)
  values (p_couple_id,v_next_epoch,'pending',p_reason,v_actor);

  insert into public.couple_crypto_epoch_members(
    couple_id,epoch,user_id,member_slot,member_joined_at
  )
  select p_couple_id,v_next_epoch,cm.user_id,cm.slot,cm.joined_at
    from public.couple_members cm
   where cm.couple_id = p_couple_id and cm.revoked_at is null
   order by cm.slot;

  update public.couple_crypto_state
     set status = 'preparing',
         pending_epoch = v_next_epoch,
         updated_at = pg_catalog.now()
   where couple_id = p_couple_id;

  return v_next_epoch;
end;
$function$;

create or replace function public.activate_couple_crypto_epoch(
  p_couple_id uuid,
  p_epoch integer
) returns void
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_actor uuid := (select auth.uid());
  v_snapshot_count integer;
  v_active_count integer;
  v_key_count integer;
  v_envelope_count integer;
  v_confirmation_count integer;
begin
  if v_actor is null then
    raise exception 'authentication_required' using errcode = '28000';
  end if;

  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(p_couple_id::text, 0)
  );
  perform 1 from public.couples c
   where c.id = p_couple_id and c.status = 'active'
   for update;
  if not found then
    raise exception 'couple_unavailable' using errcode = 'P0002';
  end if;

  if not private.cc_is_crypto_epoch_member(p_couple_id,p_epoch) then
    raise exception 'not_epoch_member' using errcode = '42501';
  end if;

  perform 1 from public.couple_crypto_state s
   where s.couple_id = p_couple_id and s.pending_epoch = p_epoch
     and s.status = 'preparing'
   for update;
  if not found then
    raise exception 'epoch_not_pending' using errcode = '55000';
  end if;

  select pg_catalog.count(*) into v_snapshot_count
    from public.couple_crypto_epoch_members em
   where em.couple_id = p_couple_id and em.epoch = p_epoch;

  select pg_catalog.count(*) into v_active_count
    from public.couple_members cm
   where cm.couple_id = p_couple_id and cm.revoked_at is null;

  if v_snapshot_count = 0 or v_snapshot_count <> v_active_count
     or exists (
       select 1
       from public.couple_crypto_epoch_members em
       left join public.couple_members cm
         on cm.couple_id = em.couple_id
        and cm.user_id = em.user_id
        and cm.joined_at = em.member_joined_at
        and cm.revoked_at is null
       where em.couple_id = p_couple_id and em.epoch = p_epoch
         and cm.user_id is null
     )
     or exists (
       select 1 from public.couple_members cm
       where cm.couple_id = p_couple_id and cm.revoked_at is null
         and not exists (
           select 1 from public.couple_crypto_epoch_members em
           where em.couple_id = cm.couple_id and em.epoch = p_epoch
             and em.user_id = cm.user_id and em.member_joined_at = cm.joined_at
         )
     ) then
    raise exception 'membership_changed_during_epoch_setup' using errcode = '40001';
  end if;

  select pg_catalog.count(*) into v_key_count
    from public.couple_crypto_epoch_public_keys k
   where k.couple_id = p_couple_id and k.epoch = p_epoch;
  select pg_catalog.count(*) into v_envelope_count
    from public.couple_crypto_epoch_key_envelopes e
   where e.couple_id = p_couple_id and e.epoch = p_epoch;

  if v_key_count <> v_snapshot_count or v_envelope_count <> v_snapshot_count then
    raise exception 'missing_public_key_or_dek_envelope' using errcode = '23514';
  end if;

  if v_snapshot_count = 1 then
    if exists (
      select 1 from public.couple_crypto_epoch_key_envelopes e
      where e.couple_id = p_couple_id and e.epoch = p_epoch
        and e.created_by <> e.recipient_user_id
    ) then
      raise exception 'invalid_solo_epoch_envelope' using errcode = '23514';
    end if;
    if exists (
      select 1 from public.couple_crypto_epoch_fingerprint_confirmations f
      where f.couple_id = p_couple_id and f.epoch = p_epoch
    ) then
      raise exception 'unexpected_solo_fingerprint_confirmation' using errcode = '23514';
    end if;
  elsif v_snapshot_count = 2 then
    select pg_catalog.count(*) into v_confirmation_count
      from public.couple_crypto_epoch_fingerprint_confirmations f
     where f.couple_id = p_couple_id and f.epoch = p_epoch;

    if v_confirmation_count <> 2
       or exists (
         select 1
         from public.couple_crypto_epoch_members a
         cross join public.couple_crypto_epoch_members b
         where a.couple_id = p_couple_id and a.epoch = p_epoch
           and b.couple_id = a.couple_id and b.epoch = a.epoch
           and a.user_id <> b.user_id
           and not exists (
             select 1 from public.couple_crypto_epoch_fingerprint_confirmations f
             where f.couple_id = a.couple_id and f.epoch = a.epoch
               and f.confirmer_user_id = a.user_id
               and f.subject_user_id = b.user_id
           )
       )
       or exists (
         select 1 from public.couple_crypto_epoch_key_envelopes e
         where e.couple_id = p_couple_id and e.epoch = p_epoch
           and e.created_by = e.recipient_user_id
       ) then
      raise exception 'mutual_fingerprint_confirmation_required' using errcode = '23514';
    end if;
  else
    raise exception 'unsupported_epoch_member_count' using errcode = '23514';
  end if;

  update public.couple_crypto_epochs
     set status = 'retired'
   where couple_id = p_couple_id and status in ('active','rotation_required');

  update public.couple_crypto_epochs
     set status = 'active', activated_at = pg_catalog.now()
   where couple_id = p_couple_id and epoch = p_epoch and status = 'pending';

  update public.couple_crypto_state
     set current_epoch = p_epoch,
         pending_epoch = null,
         status = 'keys_ready',
         sync_enabled = false,
         updated_at = pg_catalog.now()
   where couple_id = p_couple_id;
end;
$function$;

-- State row for couples created after this draft is applied.
create or replace function private.cc_init_crypto_state()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
begin
  insert into public.couple_crypto_state(couple_id)
  values (new.id)
  on conflict (couple_id) do nothing;
  return new;
end;
$function$;

create trigger couples_init_crypto_state
after insert on public.couples
for each row execute function private.cc_init_crypto_state();

alter table public.couple_crypto_state enable row level security;
alter table public.couple_crypto_epochs enable row level security;
alter table public.couple_crypto_epoch_members enable row level security;
alter table public.couple_crypto_epoch_public_keys enable row level security;
alter table public.couple_crypto_epoch_key_envelopes enable row level security;
alter table public.couple_crypto_epoch_fingerprint_confirmations enable row level security;

revoke all on table public.couple_crypto_state,
  public.couple_crypto_epochs,
  public.couple_crypto_epoch_members,
  public.couple_crypto_epoch_public_keys,
  public.couple_crypto_epoch_key_envelopes,
  public.couple_crypto_epoch_fingerprint_confirmations
from public, anon, authenticated, service_role;

grant select on public.couple_crypto_state,
  public.couple_crypto_epochs,
  public.couple_crypto_epoch_members
to authenticated;

grant select, insert on public.couple_crypto_epoch_public_keys,
  public.couple_crypto_epoch_key_envelopes,
  public.couple_crypto_epoch_fingerprint_confirmations
to authenticated;

grant usage on schema private to authenticated;
revoke all on function private.cc_is_crypto_epoch_member(uuid,integer) from public, anon;
grant execute on function private.cc_is_crypto_epoch_member(uuid,integer) to authenticated;
revoke all on function private.cc_mark_crypto_rotation(uuid,text) from public, anon, authenticated;
revoke all on function private.cc_init_crypto_state() from public, anon, authenticated;

revoke all on function public.begin_couple_crypto_epoch(uuid,text) from public, anon;
grant execute on function public.begin_couple_crypto_epoch(uuid,text) to authenticated;
revoke all on function public.activate_couple_crypto_epoch(uuid,integer) from public, anon;
grant execute on function public.activate_couple_crypto_epoch(uuid,integer) to authenticated;

create policy couple_crypto_state_select_active_member
  on public.couple_crypto_state for select to authenticated
  using ((select private.is_active_couple_member(couple_id)));

create policy couple_crypto_epochs_select_epoch_members
  on public.couple_crypto_epochs for select to authenticated
  using ((select private.cc_is_crypto_epoch_member(couple_id,epoch)));

create policy couple_crypto_epoch_members_select_epoch_members
  on public.couple_crypto_epoch_members for select to authenticated
  using ((select private.cc_is_crypto_epoch_member(couple_id,epoch)));

create policy couple_crypto_epoch_public_keys_select_epoch_members
  on public.couple_crypto_epoch_public_keys for select to authenticated
  using ((select private.cc_is_crypto_epoch_member(couple_id,epoch)));

create policy couple_crypto_epoch_public_keys_insert_own_pending
  on public.couple_crypto_epoch_public_keys for insert to authenticated
  with check (
    user_id = (select auth.uid())
    and (select private.cc_is_crypto_epoch_member(couple_id,epoch))
    and exists (
      select 1 from public.couple_crypto_epochs e
      where e.couple_id = couple_crypto_epoch_public_keys.couple_id
        and e.epoch = couple_crypto_epoch_public_keys.epoch
        and e.status = 'pending'
    )
  );

create policy couple_crypto_epoch_key_envelopes_select_recipient
  on public.couple_crypto_epoch_key_envelopes for select to authenticated
  using (
    recipient_user_id = (select auth.uid())
    and (select private.cc_is_crypto_epoch_member(couple_id,epoch))
  );

create policy couple_crypto_epoch_key_envelopes_insert_peer_or_solo
  on public.couple_crypto_epoch_key_envelopes for insert to authenticated
  with check (
    created_by = (select auth.uid())
    and (select private.cc_is_crypto_epoch_member(couple_id,epoch))
    and exists (
      select 1 from public.couple_crypto_epoch_members em
      where em.couple_id = couple_crypto_epoch_key_envelopes.couple_id
        and em.epoch = couple_crypto_epoch_key_envelopes.epoch
        and em.user_id = couple_crypto_epoch_key_envelopes.recipient_user_id
    )
    and exists (
      select 1 from public.couple_crypto_epochs e
      where e.couple_id = couple_crypto_epoch_key_envelopes.couple_id
        and e.epoch = couple_crypto_epoch_key_envelopes.epoch
        and e.status = 'pending'
    )
    and (
      (
        recipient_user_id <> (select auth.uid())
        and exists (
          select 1 from public.couple_crypto_epoch_fingerprint_confirmations f
          where f.couple_id = couple_crypto_epoch_key_envelopes.couple_id
            and f.epoch = couple_crypto_epoch_key_envelopes.epoch
            and f.confirmer_user_id = (select auth.uid())
            and f.subject_user_id = couple_crypto_epoch_key_envelopes.recipient_user_id
        )
      )
      or
      (
        recipient_user_id = (select auth.uid())
        and (select pg_catalog.count(*) from public.couple_crypto_epoch_members em
             where em.couple_id = couple_crypto_epoch_key_envelopes.couple_id
               and em.epoch = couple_crypto_epoch_key_envelopes.epoch) = 1
      )
    )
  );

create policy couple_crypto_epoch_fingerprint_confirmations_select_epoch_members
  on public.couple_crypto_epoch_fingerprint_confirmations for select to authenticated
  using ((select private.cc_is_crypto_epoch_member(couple_id,epoch)));

create policy couple_crypto_epoch_fingerprint_confirmations_insert_own_peer
  on public.couple_crypto_epoch_fingerprint_confirmations for insert to authenticated
  with check (
    confirmer_user_id = (select auth.uid())
    and subject_user_id <> (select auth.uid())
    and (select private.cc_is_crypto_epoch_member(couple_id,epoch))
    and exists (
      select 1 from public.couple_crypto_epoch_public_keys k
      where k.couple_id = couple_crypto_epoch_fingerprint_confirmations.couple_id
        and k.epoch = couple_crypto_epoch_fingerprint_confirmations.epoch
        and k.user_id = couple_crypto_epoch_fingerprint_confirmations.subject_user_id
        and k.fingerprint = couple_crypto_epoch_fingerprint_confirmations.fingerprint
    )
    and exists (
      select 1 from public.couple_crypto_epochs e
      where e.couple_id = couple_crypto_epoch_fingerprint_confirmations.couple_id
        and e.epoch = couple_crypto_epoch_fingerprint_confirmations.epoch
        and e.status = 'pending'
    )
  );

comment on table public.couple_crypto_epochs is
  'Draft E2E key epochs. Active means key envelopes are ready, not that record sync is enabled.';
comment on table public.couple_crypto_epoch_key_envelopes is
  'Draft per-recipient encrypted epoch DEK envelopes; SELECT is recipient-only.';
comment on table public.couple_crypto_epoch_fingerprint_confirmations is
  'Draft mutual peer fingerprint confirmations; never accepts a client-supplied confirmed boolean.';
comment on column public.couple_crypto_state.sync_enabled is
  'Intentionally constrained false until encrypted records and quiz migrations are implemented and verified.';

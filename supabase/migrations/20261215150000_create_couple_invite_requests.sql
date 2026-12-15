create table public.couple_invite_requests (
  id uuid primary key default gen_random_uuid(),
  invite_id uuid not null references public.couple_invites(id) on delete restrict,
  requester_id uuid not null references auth.users(id) on delete restrict,
  status text not null default 'pending'
    check (status in ('pending', 'approved', 'rejected', 'canceled')),
  requested_at timestamptz not null default now(),
  reviewed_at timestamptz,
  reviewed_by uuid references auth.users(id) on delete restrict,
  constraint couple_invite_requests_review_consistency check (
    (status = 'pending' and reviewed_at is null and reviewed_by is null)
    or
    (status <> 'pending' and reviewed_at is not null and reviewed_by is not null)
  ),
  constraint couple_invite_requests_one_per_identity unique (invite_id, requester_id)
);

create unique index couple_invite_requests_one_pending_per_invite
  on public.couple_invite_requests(invite_id)
  where status = 'pending';

create index couple_invite_requests_requester_status
  on public.couple_invite_requests(requester_id, status, requested_at desc);

alter table public.couple_invite_requests enable row level security;

revoke all on public.couple_invite_requests from anon, authenticated;

comment on table public.couple_invite_requests is
  'Pedidos de entrada vinculados a convites; acesso direto bloqueado, leitura e decisão apenas por funções server-side autorizadas.';

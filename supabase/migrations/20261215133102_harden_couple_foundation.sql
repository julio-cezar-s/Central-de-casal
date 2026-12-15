create policy couple_invites_deny_direct_access
on public.couple_invites
for all to authenticated
using (false)
with check (false);

create index couples_created_by_idx on public.couples(created_by);
create index couple_members_user_id_idx on public.couple_members(user_id);
create index couple_invites_created_by_idx on public.couple_invites(created_by);
create index couple_invites_accepted_by_idx on public.couple_invites(accepted_by);
create index couple_records_created_by_idx on public.couple_records(created_by);
create index couple_records_updated_by_idx on public.couple_records(updated_by);
create index couple_settings_created_by_idx on public.couple_settings(created_by);
create index couple_settings_updated_by_idx on public.couple_settings(updated_by);
create index couple_audit_actor_id_idx on public.couple_audit(actor_id);

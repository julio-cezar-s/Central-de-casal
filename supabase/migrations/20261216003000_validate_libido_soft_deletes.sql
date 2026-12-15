-- Exclusões lógicas também passam pela validação de identidade e consentimento.
-- Sem isso, um membro poderia alterar deleted_at de um registro de libido de outra pessoa.

drop trigger if exists couple_records_validate_libido_sharing
  on public.couple_records;

create trigger couple_records_validate_libido_sharing
before insert or update of record_type, data, deleted_at
on public.couple_records
for each row
execute function private.validate_libido_sharing_consent();

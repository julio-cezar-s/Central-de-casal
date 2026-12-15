create or replace function private.stamp_shared_row()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
begin
 if (select auth.uid()) is null then
  raise exception 'Authentication required' using errcode = '28000';
 end if;

 if tg_op = 'INSERT' then
  new.created_by := (select auth.uid());
  new.updated_by := (select auth.uid());
  new.created_at := now();
  new.updated_at := now();
  new.revision := 1;
 else
  if new.couple_id is distinct from old.couple_id then
   raise exception 'couple_id is immutable' using errcode = '22000';
  end if;

  if tg_table_name = 'couple_records' then
   if new.id is distinct from old.id
      or new.record_type is distinct from old.record_type
      or new.record_key is distinct from old.record_key then
    raise exception 'Record identity fields are immutable' using errcode = '22000';
   end if;
  end if;

  new.created_by := old.created_by;
  new.created_at := old.created_at;
  new.updated_by := (select auth.uid());
  new.updated_at := now();
  new.revision := old.revision + 1;
 end if;
 return new;
end;
$$;

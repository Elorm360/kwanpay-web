-- The backup login and the "backup has stopped" alert. The final RAISE undoes
-- everything. Success message: BACKUPS_TESTS_PASSED.
do $$
declare
  r pg_roles;
begin
  delete from public.backup_checks;
  delete from public.system_alerts;

  -- 1. The login reads everything and changes nothing.
  select * into r from pg_roles where rolname = 'kwanpay_backup';
  if r.rolsuper or r.rolcreaterole or r.rolcreatedb or not r.rolbypassrls then
    raise exception 'T1 the backup login has the wrong powers';
  end if;
  if exists (select 1 from pg_class c where c.relnamespace = 'public'::regnamespace and c.relkind = 'r'
      and (not has_table_privilege('kwanpay_backup', c.oid, 'select')
        or has_table_privilege('kwanpay_backup', c.oid, 'insert, update, delete, truncate'))) then
    raise exception 'T1 a table is hidden from the backup, or open to changes';
  end if;
  if not has_table_privilege('kwanpay_backup', 'auth.users', 'select') then
    raise exception 'T1 accounts are hidden from the backup';
  end if;
  if not has_function_privilege('kwanpay_backup', 'public.record_backup(bigint)', 'execute')
    or has_function_privilege('authenticated', 'public.record_backup(bigint)', 'execute')
    or has_function_privilege('anon', 'public.record_backup(bigint)', 'execute') then
    raise exception 'T1 the wrong people can report a backup';
  end if;

  -- 2. Silent before set-up, and after a fresh backup.
  perform public.check_backups();
  perform public.record_backup(1000);
  perform public.check_backups();
  if exists (select 1 from public.system_alerts) then raise exception 'T2 a false alarm'; end if;

  -- 3. An alert when they stop, cleared by the next one.
  update public.backup_checks set finished_at = now() - interval '37 hours';
  perform public.check_backups();
  perform public.check_backups();
  if (select count(*) from public.system_alerts where kind = 'backup_stopped' and resolved_at is null) <> 1 then
    raise exception 'T3 no alert, or more than one';
  end if;
  perform public.record_backup(1000);
  perform public.check_backups();
  if exists (select 1 from public.system_alerts where resolved_at is null) then raise exception 'T3 not cleared'; end if;

  raise exception 'BACKUPS_TESTS_PASSED';
end $$;

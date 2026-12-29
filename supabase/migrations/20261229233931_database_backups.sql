-- Daily backups: a login that can only read, and an alert when they stop.
-- See docs/BACKUPS.md.

-- It can't sign in until setup.mjs gives it a password. Row security would
-- hide rows from a backup, so it is exempt.
do $$
begin
  if not exists (select 1 from pg_roles where rolname = 'kwanpay_backup') then
    create role kwanpay_backup nologin bypassrls connection limit 5;
  end if;
end $$;
grant pg_read_all_data to kwanpay_backup;

create table public.backup_checks (
  id bigint generated always as identity primary key,
  finished_at timestamptz not null default now(),
  bytes bigint not null check (bytes > 0)
);
comment on table public.backup_checks is
  'One row per backup that was stored and then restored successfully as a test.';
alter table public.backup_checks enable row level security;
revoke all on public.backup_checks from public, anon, authenticated, service_role;
grant select on public.backup_checks to service_role;

-- The only thing the backup login can change.
create function public.record_backup(p_bytes bigint)
returns void
language sql
security definer
set search_path = ''
as $$
  delete from public.backup_checks where finished_at < now() - interval '90 days';
  insert into public.backup_checks (bytes) values (p_bytes);
$$;
revoke all on function public.record_backup(bigint) from public, anon, authenticated, service_role;
grant execute on function public.record_backup(bigint) to kwanpay_backup;

-- Silent until the first backup, so nobody is alerted before set-up.
create function public.check_backups()
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if (select max(finished_at) from public.backup_checks) < now() - interval '36 hours' then
    perform public.open_alert('backup_stopped', '', 'The daily backup has stopped',
      'No copy of the data has been stored and tested for over 36 hours. Look at the last run in kwanpay-backups on GitHub.');
  else
    perform public.clear_alert('backup_stopped');
  end if;
end;
$$;
revoke all on function public.check_backups() from public, anon, authenticated, service_role;

select cron.schedule('check-backups', '40 * * * *', 'select public.check_backups()');

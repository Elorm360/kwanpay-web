-- Problem alerts: KwanPay checks itself every ten minutes and tells its
-- admins when something breaks, and again when it clears.
--
-- 1. The system-monitor edge function tests what the database can't see (the
--    wallet service, the payment network, the fee account) and reports here.
-- 2. check_system() turns those reports, and what the database knows
--    itself, into alerts. One alert stays open per problem.
-- 3. Opening or clearing an alert notifies the chosen people's phones,
--    through the same notifications as payments.
--
-- If all of this stops, the website's /api/health says so, and a GitHub
-- schedule outside KwanPay emails about it. See docs/ALERTS.md.

-- ── Tables ───────────────────────────────────────────────
create table public.system_monitors (
  name text primary key check (name in ('wallet_service', 'payment_network', 'sponsor_balance')),
  ok boolean not null,
  failures integer not null default 0,
  detail text not null default '',
  checked_at timestamptz not null default now(),
  last_ok_at timestamptz
);
comment on table public.system_monitors is
  'The latest result of each outside check. failures counts them in a row.';

create table public.system_alerts (
  id uuid primary key default gen_random_uuid(),
  kind text not null,
  -- What it is about, when there can be several of a kind: a reference.
  subject text not null default '',
  title text not null check (length(title) between 1 and 100),
  body text not null check (length(body) between 1 and 300),
  opened_at timestamptz not null default now(),
  resolved_at timestamptz
);
create unique index system_alerts_one_open on public.system_alerts (kind, subject) where resolved_at is null;
create index system_alerts_opened_idx on public.system_alerts (opened_at desc);
comment on table public.system_alerts is 'Problems KwanPay found in itself. Open until resolved_at is set.';

create table public.alert_recipients (
  user_id uuid primary key references auth.users (id) on delete cascade,
  added_by uuid references public.admin_users (id) on delete set null,
  added_at timestamptz not null default now()
);
comment on table public.alert_recipients is
  'App accounts whose phones get problem alerts. Chosen by an admin or owner.';

alter table public.system_monitors enable row level security;
alter table public.system_alerts enable row level security;
alter table public.alert_recipients enable row level security;
revoke all on public.system_monitors, public.system_alerts, public.alert_recipients
  from public, anon, authenticated, service_role;
grant select on public.system_monitors, public.system_alerts, public.alert_recipients to service_role;

alter table public.notifications drop constraint notifications_kind_check;
alter table public.notifications add constraint notifications_kind_check check (kind in
  ('payment_received', 'payment_sent', 'transfer_received', 'payment_unmatched', 'system_alert'));

-- ── Opening and clearing ─────────────────────────────────
create function public.notify_alert_recipients(p_title text, p_body text, p_reference text)
returns void
language sql
security definer
set search_path = ''
as $$
  insert into public.notifications (user_id, kind, title, body, reference)
  select user_id, 'system_alert', p_title, p_body, p_reference from public.alert_recipients
  on conflict do nothing;
$$;

create function public.open_alert(p_kind text, p_subject text, p_title text, p_body text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  opened uuid;
begin
  insert into public.system_alerts (kind, subject, title, body)
  values (p_kind, p_subject, p_title, p_body)
  on conflict (kind, subject) where resolved_at is null do nothing
  returning id into opened;
  -- Already open: they have been told.
  if opened is not null then
    perform public.notify_alert_recipients(p_title, p_body, opened::text);
  end if;
end;
$$;

create function public.clear_alert(p_kind text, p_subject text default '')
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  cleared public.system_alerts;
begin
  update public.system_alerts set resolved_at = now()
  where kind = p_kind and subject = p_subject and resolved_at is null
  returning * into cleared;
  if cleared.id is not null then
    perform public.notify_alert_recipients(
      'Cleared: ' || cleared.title, 'This is no longer a problem.', cleared.id::text || ':cleared');
  end if;
end;
$$;

-- ── The checks ───────────────────────────────────────────
create function public.check_system()
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  books public.ledger_checks;
  monitor public.system_monitors;
  item record;
begin
  -- The books.
  select * into books from public.ledger_checks order by checked_at desc limit 1;
  if books.problem_count > 0 then
    perform public.open_alert('books_disagree', '', 'The books don''t agree',
      books.problem_count || ' found in the last check. Open Wallets in the admin area to see them.');
  else
    perform public.clear_alert('books_disagree');
  end if;
  if books.checked_at is null or books.checked_at < now() - interval '36 hours' then
    perform public.open_alert('books_unchecked', '', 'The nightly books check has stopped',
      'Balances have not been compared with the payment records for over 36 hours.');
  else
    perform public.clear_alert('books_unchecked');
  end if;

  -- The outside checks. One failure may be a blip, so the wallet service
  -- and network need two in a row. Low funds are never a blip.
  for monitor in select * from public.system_monitors loop
    if monitor.ok then
      perform public.clear_alert(monitor.name);
    elsif monitor.name = 'wallet_service' and monitor.failures >= 2 then
      perform public.open_alert('wallet_service', '', 'The wallet service has stopped working',
        'People can''t pay or open wallets. Check your DFNS account and plan first. ' || monitor.detail);
    elsif monitor.name = 'payment_network' and monitor.failures >= 2 then
      perform public.open_alert('payment_network', '', 'The payment network can''t be reached',
        'Payments can''t be sent or confirmed until it is back. ' || monitor.detail);
    elsif monitor.name = 'sponsor_balance' then
      perform public.open_alert('sponsor_balance', '', 'The fee account is running low',
        'It pays network fees and opens new wallets. When it is empty, both stop. ' || monitor.detail);
    end if;
  end loop;
  if (select max(checked_at) from public.system_monitors) < now() - interval '30 minutes' then
    perform public.open_alert('monitor_stopped', '', 'The outside checks have stopped',
      'Nothing is watching the wallet service, the payment network or the fee account.');
  else
    perform public.clear_alert('monitor_stopped');
  end if;

  -- Payments someone began that neither finished nor were called off. The
  -- background check looks for the money until an hour after the code
  -- expires; after that, or a day, there is nothing left to wait for.
  for item in
    select reference, amount from public.payment_requests
    where paying_by is not null and status in ('open', 'cancelled')
      and paying_until < now() - interval '10 minutes'
      and paying_until > now() - interval '1 day'
      and expires_at > now() - interval '1 hour'
  loop
    perform public.open_alert('payment_stuck', item.reference, 'A payment didn''t finish',
      public.notification_amount(item.amount, 'USDC') || ', ' || item.reference
        || '. It was started but no money has been confirmed. Look it up under Wallets.');
  end loop;
  for item in
    select a.subject from public.system_alerts a
    where a.kind = 'payment_stuck' and a.resolved_at is null and not exists (
      select 1 from public.payment_requests r
      where r.reference = a.subject and r.paying_by is not null and r.status in ('open', 'cancelled')
        and r.paying_until > now() - interval '1 day' and r.expires_at > now() - interval '1 hour')
  loop
    perform public.clear_alert('payment_stuck', item.subject);
  end loop;

  -- Sends and withdrawals still waiting after a day.
  for item in
    select reference, type, amount, currency from public.transactions
    where status = 'Pending' and type in ('Send', 'Withdrawal') and reference is not null
      and created_at < now() - interval '1 day'
  loop
    perform public.open_alert('transfer_waiting', item.reference, 'Money has been waiting for a day',
      item.type || ' of ' || public.notification_amount(item.amount, item.currency) || ', '
        || item.reference || '. Look it up under Wallets.');
  end loop;
  for item in
    select a.subject from public.system_alerts a
    where a.kind = 'transfer_waiting' and a.resolved_at is null and not exists (
      select 1 from public.transactions t where t.reference = a.subject and t.status = 'Pending')
  loop
    perform public.clear_alert('transfer_waiting', item.subject);
  end loop;

  -- Phone notifications that aren't going out.
  if exists (
    select 1 from public.notifications n
    where n.pushed_at is null
      and n.created_at between now() - interval '1 day' and now() - interval '10 minutes'
      and exists (select 1 from public.device_tokens d
        where d.user_id = n.user_id and d.created_at <= n.created_at)
  ) then
    perform public.open_alert('phones_unreached', '', 'Phone notifications aren''t being sent',
      'At least one from the last day did not reach a phone. People still see them in the app.');
  else
    perform public.clear_alert('phones_unreached');
  end if;
end;
$$;

-- What system-monitor reports: [{"name", "ok", "detail"}, ...]. A check it
-- could not make is left out, and keeps its last result.
create function public.record_monitor_results(p_results jsonb)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.system_monitors as m (name, ok, failures, detail, checked_at, last_ok_at)
  select r.name, r.ok, case when r.ok then 0 else 1 end, left(coalesce(r.detail, ''), 120), now(),
         case when r.ok then now() end
  from jsonb_to_recordset(p_results) as r(name text, ok boolean, detail text)
  on conflict (name) do update set
    ok = excluded.ok,
    failures = case when excluded.ok then 0 else m.failures + 1 end,
    detail = excluded.detail,
    checked_at = now(),
    last_ok_at = coalesce(excluded.last_ok_at, m.last_ok_at);
  perform public.check_system();
end;
$$;

-- ── Running it ───────────────────────────────────────────
-- The same call as call_payment_worker made, for any background function.
create function public.call_background_function(p_name text)
returns void
language plpgsql
security definer
set search_path to ''
as $function$
declare
  base text;
  secret text;
begin
  select decrypted_secret into base from vault.decrypted_secrets where name = 'project_url';
  select decrypted_secret into secret from vault.decrypted_secrets where name = 'payment_worker_secret';
  if base is null or secret is null then
    return;
  end if;
  perform net.http_post(
    url := rtrim(base, '/') || '/functions/v1/' || p_name,
    body := '{}'::jsonb,
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-worker-secret', secret),
    timeout_milliseconds := 30000
  );
exception when others then
  raise warning 'calling % failed: %', p_name, sqlerrm;
end;
$function$;

create or replace function public.call_payment_worker()
returns void
language sql
security definer
set search_path to ''
as $function$
  select public.call_background_function('payment-worker');
$function$;

create function public.system_monitor_tick()
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform public.call_background_function('system-monitor');
  perform public.check_system();
end;
$$;

-- ── What admins do ───────────────────────────────────────
create function public.require_admin(p_admin_id uuid)
returns void
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if not exists (select 1 from public.admin_users
      where id = p_admin_id and is_active and role in ('admin', 'owner')) then
    raise exception 'Only an admin or owner can do this';
  end if;
end;
$$;

create function public.admin_set_alert_recipient(p_admin_id uuid, p_email text, p_on boolean)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  person uuid;
begin
  perform public.require_admin(p_admin_id);
  select id into person from auth.users where lower(email) = lower(trim(p_email));
  if person is null then
    raise exception 'No KwanPay app account uses that email';
  end if;
  if not coalesce(p_on, false) then
    delete from public.alert_recipients where user_id = person;
    return;
  end if;
  if (select count(*) from public.alert_recipients) >= 10 then
    raise exception 'Ten people already get alerts. Remove one first';
  end if;
  insert into public.alert_recipients (user_id, added_by) values (person, p_admin_id)
  on conflict do nothing;
end;
$$;

create function public.admin_list_alert_recipients()
returns table (email text, phones bigint)
language sql
stable
security definer
set search_path = ''
as $$
  select u.email::text, (select count(*) from public.device_tokens d where d.user_id = r.user_id)
  from public.alert_recipients r join auth.users u on u.id = r.user_id
  order by r.added_at;
$$;

create function public.admin_send_test_alert(p_admin_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform public.require_admin(p_admin_id);
  if not exists (select 1 from public.alert_recipients r
      join public.device_tokens d on d.user_id = r.user_id) then
    raise exception 'Nobody on the list has a phone with notifications on';
  end if;
  perform public.notify_alert_recipients('Test alert',
    'Alerts are working. Nothing is wrong.', 'test:' || gen_random_uuid());
end;
$$;

do $do$
declare
  fn text;
begin
  foreach fn in array array[
    'notify_alert_recipients(text, text, text)', 'open_alert(text, text, text, text)',
    'clear_alert(text, text)', 'check_system()', 'record_monitor_results(jsonb)',
    'call_background_function(text)', 'call_payment_worker()', 'system_monitor_tick()',
    'require_admin(uuid)', 'admin_set_alert_recipient(uuid, text, boolean)',
    'admin_list_alert_recipients()', 'admin_send_test_alert(uuid)'
  ] loop
    execute format('revoke all on function public.%s from public, anon, authenticated, service_role', fn);
  end loop;
end;
$do$;
grant execute on function public.record_monitor_results(jsonb) to service_role;
grant execute on function public.admin_set_alert_recipient(uuid, text, boolean) to service_role;
grant execute on function public.admin_list_alert_recipients() to service_role;
grant execute on function public.admin_send_test_alert(uuid) to service_role;

select cron.schedule('system-monitor', '*/10 * * * *', 'select public.system_monitor_tick()');

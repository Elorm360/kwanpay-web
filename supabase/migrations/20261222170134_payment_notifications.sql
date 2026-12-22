-- Payment notifications.
--
-- 1. A notification is written by the database in the same transaction that
--    records the money, so none is missed whichever path recorded it.
-- 2. The payment-worker edge function sends it to the person's phones.
-- 3. A one-minute timer asks the worker to look for payments to open
--    requests, so they are picked up with nobody watching the code.
--
-- The worker's address is the Vault secret `project_url`
-- (https://<project>.supabase.co), set once per environment. Until it
-- exists, notifications still appear in the app; nothing is sent.

create extension if not exists pg_net;
create extension if not exists pg_cron;

-- ── Tables ───────────────────────────────────────────────────────────────

create table public.notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  kind text not null check (kind in
    ('payment_received', 'payment_sent', 'transfer_received', 'payment_unmatched')),
  title text not null check (length(title) between 1 and 120),
  body text not null check (length(body) between 1 and 300),
  -- What it is about: a transaction or payment request reference, or the
  -- unmatched payment's id. One notification per person, kind and subject.
  reference text not null,
  created_at timestamptz not null default now(),
  read_at timestamptz,
  pushed_at timestamptz,
  push_claimed_at timestamptz,
  push_attempts smallint not null default 0,
  unique (user_id, kind, reference)
);
create index notifications_user_idx on public.notifications (user_id, created_at desc);
create index notifications_unsent_idx on public.notifications (created_at) where pushed_at is null;

alter table public.notifications enable row level security;
create policy "People see their own notifications" on public.notifications
  for select to authenticated using (user_id = (select auth.uid()));
revoke all on public.notifications from anon, authenticated;
grant select (id, user_id, kind, title, body, reference, created_at, read_at)
  on public.notifications to authenticated;
comment on table public.notifications is
  'What the app shows under the bell. Written by triggers on payments; sent to phones by payment-worker.';

create table public.device_tokens (
  token text primary key check (length(token) between 20 and 4096),
  user_id uuid not null references auth.users (id) on delete cascade,
  platform text not null check (platform in ('android', 'ios')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index device_tokens_user_idx on public.device_tokens (user_id);
alter table public.device_tokens enable row level security;
revoke all on public.device_tokens from anon, authenticated;
-- No policies: the app goes through register_device_token.
comment on table public.device_tokens is
  'Phones that asked for notifications. Removed at sign-out or when Firebase says the token is dead.';

alter table public.payment_requests add column if not exists last_checked_at timestamptz;
comment on column public.payment_requests.last_checked_at is
  'When the background check last looked for a payment to this request.';

-- ── What the app calls ───────────────────────────────────────────────────

-- Ties this phone to the signed-in person. A phone belongs to whoever
-- signed in on it last, so an earlier account's alerts stop arriving.
create function public.register_device_token(p_token text, p_platform text)
returns void
language plpgsql
security definer
set search_path to ''
as $function$
declare
  caller uuid := auth.uid();
begin
  if caller is null then
    raise exception 'Not authenticated';
  end if;
  insert into public.device_tokens as d (token, user_id, platform)
  values (p_token, caller, p_platform)
  on conflict (token) do update
    set user_id = excluded.user_id,
        platform = excluded.platform,
        created_at = case when d.user_id = excluded.user_id then d.created_at else now() end,
        updated_at = now();
  -- Keep each person's ten most recent phones.
  delete from public.device_tokens
  where user_id = caller and token not in (
    select t.token from public.device_tokens t
    where t.user_id = caller order by t.updated_at desc limit 10
  );
end;
$function$;

create function public.unregister_device_token(p_token text)
returns void
language sql
security definer
set search_path to ''
as $function$
  delete from public.device_tokens where token = p_token and user_id = auth.uid();
$function$;

create function public.mark_notifications_read()
returns void
language sql
security definer
set search_path to ''
as $function$
  update public.notifications set read_at = now()
  where user_id = auth.uid() and read_at is null;
$function$;

revoke all on function public.register_device_token(text, text) from public, anon;
revoke all on function public.unregister_device_token(text) from public, anon;
revoke all on function public.mark_notifications_read() from public, anon;
grant execute on function public.register_device_token(text, text) to authenticated;
grant execute on function public.unregister_device_token(text) to authenticated;
grant execute on function public.mark_notifications_read() to authenticated;

-- ── Writing notifications ────────────────────────────────────────────────

create function public.notification_amount(p_amount numeric, p_currency text)
returns text
language sql
immutable
set search_path to ''
as $function$
  select case upper(p_currency)
    when 'GHS' then 'GH₵ '
    when 'USDC' then 'USD '
    else upper(p_currency) || ' '
  end || to_char(p_amount, 'FM999,999,999,990.00');
$function$;

-- A notification must never stop money being recorded: each trigger turns
-- its own failure into a warning.
create function public.notify_transaction()
returns trigger
language plpgsql
security definer
set search_path to ''
as $function$
begin
  if new.status <> 'Completed' or new.reference is null
     or new.type not in ('Payment', 'Receive') then
    return null;
  end if;
  if tg_op = 'UPDATE' and old.status = 'Completed' then
    return null;
  end if;
  if new.type = 'Payment' then
    insert into public.notifications (user_id, kind, title, body, reference)
    values (
      new.wallet_id, 'payment_sent', 'Payment made',
      left('You paid ' || public.notification_amount(new.amount, new.currency)
        || coalesce(' to ' || nullif(trim(split_part(new.description, ' · ', 1)), ''), '') || '.', 300),
      new.reference
    ) on conflict do nothing;
  else
    insert into public.notifications (user_id, kind, title, body, reference)
    values (
      new.wallet_id, 'transfer_received',
      'You received ' || public.notification_amount(new.amount, new.currency),
      'From another KwanPay user.', new.reference
    ) on conflict do nothing;
  end if;
  return null;
exception when others then
  raise warning 'notify_transaction failed for %: %', new.reference, sqlerrm;
  return null;
end;
$function$;

create trigger transactions_notify
  after insert or update of status on public.transactions
  for each row execute function public.notify_transaction();

create function public.notify_request_paid()
returns trigger
language plpgsql
security definer
set search_path to ''
as $function$
declare
  business public.businesses;
begin
  select * into business from public.businesses where id = new.business_id;
  if business.owner_id is null or business.is_demo then
    return null;
  end if;
  insert into public.notifications (user_id, kind, title, body, reference)
  values (
    business.owner_id, 'payment_received',
    'You received ' || public.notification_amount(new.amount, new.asset_code),
    left(coalesce(
      nullif(concat_ws(' · ', new.booking_reference, nullif(trim(new.description), '')), ''),
      'Your payment request was paid.'), 300),
    new.reference
  ) on conflict do nothing;
  return null;
exception when others then
  raise warning 'notify_request_paid failed for %: %', new.reference, sqlerrm;
  return null;
end;
$function$;

create trigger payment_requests_notify
  after update of status on public.payment_requests
  for each row when (new.status = 'paid' and old.status is distinct from 'paid')
  execute function public.notify_request_paid();

create function public.notify_unmatched_payment()
returns trigger
language plpgsql
security definer
set search_path to ''
as $function$
declare
  business public.businesses;
begin
  select * into business from public.businesses where id = new.business_id;
  if business.owner_id is null or business.is_demo then
    return null;
  end if;
  insert into public.notifications (user_id, kind, title, body, reference)
  values (
    business.owner_id, 'payment_unmatched', 'A payment needs your attention',
    public.notification_amount(new.amount, 'USDC') || ' arrived for a code that '
      || case new.reason when 'cancelled' then 'was cancelled' else 'had expired' end
      || '. Check it in your business portal.',
    new.id::text
  ) on conflict do nothing;
  return null;
exception when others then
  raise warning 'notify_unmatched_payment failed for %: %', new.id, sqlerrm;
  return null;
end;
$function$;

create trigger unmatched_payments_notify
  after insert on public.unmatched_payments
  for each row execute function public.notify_unmatched_payment();

-- ── Talking to the worker ────────────────────────────────────────────────

-- A random password between the database and the worker. It is made here,
-- kept in Vault, and never leaves the project.
do $do$
begin
  if not exists (select 1 from vault.secrets where name = 'payment_worker_secret') then
    perform vault.create_secret(
      encode(extensions.gen_random_bytes(32), 'hex'),
      'payment_worker_secret',
      'Lets the database call the payment-worker edge function');
  end if;
end;
$do$;

create function public.check_worker_secret(p_secret text)
returns boolean
language sql
stable
security definer
set search_path to ''
as $function$
  select exists (
    select 1 from vault.decrypted_secrets
    where name = 'payment_worker_secret'
      and extensions.digest(decrypted_secret, 'sha256')
        = extensions.digest(coalesce(p_secret, ''), 'sha256')
  );
$function$;

-- Asks the worker to run. pg_net sends the request after commit, so this
-- never delays or blocks a payment.
create function public.call_payment_worker()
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
    url := rtrim(base, '/') || '/functions/v1/payment-worker',
    body := '{}'::jsonb,
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-worker-secret', secret),
    timeout_milliseconds := 30000
  );
exception when others then
  raise warning 'call_payment_worker failed: %', sqlerrm;
end;
$function$;

create function public.notifications_wake_worker()
returns trigger
language plpgsql
security definer
set search_path to ''
as $function$
begin
  if exists (select 1 from added a join public.device_tokens d on d.user_id = a.user_id) then
    perform public.call_payment_worker();
  end if;
  return null;
exception when others then
  raise warning 'notifications_wake_worker failed: %', sqlerrm;
  return null;
end;
$function$;

create trigger notifications_wake_worker
  after insert on public.notifications
  referencing new table as added
  for each statement execute function public.notifications_wake_worker();

-- Requests worth looking at: open ones and those that ended in the last
-- hour (money may land late). Every minute for the first hour, then every
-- five, oldest check first.
create function public.payment_requests_due()
returns setof public.payment_requests
language sql
stable
security definer
set search_path to ''
as $function$
  select * from public.payment_requests
  where status in ('open', 'cancelled')
    and expires_at > now() - interval '1 hour'
    and (last_checked_at is null or last_checked_at < now() -
      case when created_at > now() - interval '1 hour'
        then interval '45 seconds' else interval '4 minutes 45 seconds' end)
  order by last_checked_at asc nulls first;
$function$;

create function public.claim_requests_to_check(p_limit integer default 40)
returns setof public.payment_requests
language sql
security definer
set search_path to ''
as $function$
  update public.payment_requests r set last_checked_at = now()
  where r.id in (select d.id from public.payment_requests_due() d limit greatest(1, least(p_limit, 100)))
  returning r.*;
$function$;

-- Unsent notifications for people with a phone registered before the
-- event. Anything over an hour old stays in the app only: a late buzz about
-- old money is worse than none. A claim lapses after two minutes, so a
-- crashed run is retried, up to five times.
create function public.notifications_unsent()
returns setof public.notifications
language sql
stable
security definer
set search_path to ''
as $function$
  select n.* from public.notifications n
  where n.pushed_at is null
    and n.push_attempts < 5
    and n.created_at > now() - interval '1 hour'
    and (n.push_claimed_at is null or n.push_claimed_at < now() - interval '2 minutes')
    and exists (select 1 from public.device_tokens d
      where d.user_id = n.user_id and d.created_at <= n.created_at)
  order by n.created_at;
$function$;

create function public.claim_unsent_notifications(p_limit integer default 50)
returns setof public.notifications
language sql
security definer
set search_path to ''
as $function$
  with picked as (
    select n.id from public.notifications n
    where n.id in (select u.id from public.notifications_unsent() u limit greatest(1, least(p_limit, 200)))
    for update skip locked
  )
  update public.notifications n
  set push_claimed_at = now(), push_attempts = n.push_attempts + 1
  from picked
  where n.id = picked.id
    -- Rechecked after the lock, so two workers never send the same one.
    and (n.push_claimed_at is null or n.push_claimed_at < now() - interval '2 minutes')
  returning n.*;
$function$;

create function public.payment_worker_tick()
returns void
language plpgsql
security definer
set search_path to ''
as $function$
begin
  if exists (select 1 from public.payment_requests_due())
     or exists (select 1 from public.notifications_unsent()) then
    perform public.call_payment_worker();
  end if;
end;
$function$;

do $do$
declare
  fn text;
begin
  foreach fn in array array[
    'notification_amount(numeric, text)', 'notify_transaction()', 'notify_request_paid()',
    'notify_unmatched_payment()', 'check_worker_secret(text)', 'call_payment_worker()',
    'notifications_wake_worker()', 'payment_requests_due()', 'claim_requests_to_check(integer)',
    'notifications_unsent()', 'claim_unsent_notifications(integer)', 'payment_worker_tick()'
  ] loop
    execute format('revoke all on function public.%s from public, anon, authenticated', fn);
  end loop;
end;
$do$;
grant execute on function public.check_worker_secret(text) to service_role;
grant execute on function public.claim_requests_to_check(integer) to service_role;
grant execute on function public.claim_unsent_notifications(integer) to service_role;

select cron.schedule('payment-worker', '* * * * *', 'select public.payment_worker_tick()');
-- pg_cron keeps every run; a minute timer needs its history trimmed.
select cron.schedule('trim-cron-history', '17 3 * * *',
  $$delete from cron.job_run_details where end_time < now() - interval '7 days'$$);

-- KwanPay tags (@lily28), sending USDC to a tag, and asking a tag for money.
--
-- Money itself moves on the network from the sender's own wallet; the
-- dfns-wallet Edge Function does that. These tables record what was asked
-- for before anything moves, so a lost answer can never pay twice.

-- 1. Tags ---------------------------------------------------------------

-- "lily_28" and "lily28" are too easy to mix up, so only one can exist.
create function public.tag_key(p_tag text)
returns text language sql immutable set search_path to ''
as $function$ select replace(lower(p_tag), '_', '') $function$;

create table public.wallet_tags (
  user_id uuid primary key references auth.users (id) on delete cascade,
  tag text not null check (tag ~ '^[a-z][a-z0-9_]{2,19}$' and tag !~ '__' and tag !~ '_$'),
  tag_key text not null generated always as (public.tag_key(tag)) stored unique,
  changed_at timestamptz not null default now()
);

-- Tags given up stay taken for good, so money meant for the old owner can't
-- reach somebody new. Kept without saying whose they were.
create table public.retired_tags (
  tag_key text primary key,
  retired_at timestamptz not null default now()
);

alter table public.wallet_tags enable row level security;
alter table public.retired_tags enable row level security;
revoke all on public.wallet_tags, public.retired_tags from public, anon, authenticated;
grant select on public.wallet_tags to authenticated;
grant all on public.wallet_tags, public.retired_tags to service_role;
create policy "People see their own tag" on public.wallet_tags
  for select to authenticated using (user_id = (select auth.uid()));

create function public.retire_tag()
returns trigger language plpgsql security definer set search_path to ''
as $function$
begin
  if tg_op = 'DELETE' or new.tag_key <> old.tag_key then
    insert into public.retired_tags (tag_key) values (old.tag_key) on conflict do nothing;
  end if;
  return null;
end;
$function$;
create trigger wallet_tags_retire after update or delete on public.wallet_tags
  for each row execute function public.retire_tag();

-- Names that could pass for KwanPay or its staff, including with digits
-- standing in for letters (kwanp4y, supp0rt).
create function public.tag_is_reserved(p_tag text)
returns boolean language sql immutable set search_path to ''
as $function$
  with k as (select translate(public.tag_key(p_tag), '0134578', 'oieastb') as s)
  select s ~ 'kwanpay|kwanpey|support|helpdesk|official|customercare|customerservice'
      or s in ('admin', 'administrator', 'help', 'security', 'staff', 'team', 'system', 'root',
               'moderator', 'refund', 'refunds', 'verify', 'verified', 'bank', 'momo', 'mobilemoney',
               'mtn', 'mtnmomo', 'telecel', 'airteltigo', 'bankofghana', 'kwan', 'pay', 'payment',
               'payments', 'wallet', 'everyone', 'nobody', 'null', 'undefined')
  from k
$function$;

create function public.set_my_tag(p_tag text)
returns text language plpgsql security definer set search_path to ''
as $function$
declare
  caller uuid := auth.uid();
  wanted text := lower(regexp_replace(trim(coalesce(p_tag, '')), '^@', ''));
  mine public.wallet_tags;
begin
  if caller is null then raise exception 'Sign in again to continue.'; end if;
  if wanted !~ '^[a-z][a-z0-9_]{2,19}$' or wanted ~ '__' or wanted ~ '_$' then
    raise exception 'Use 3 to 20 letters, numbers or underscores, starting with a letter.';
  end if;
  if public.tag_is_reserved(wanted) then
    raise exception 'That tag isn''t available. Try another.';
  end if;

  select * into mine from public.wallet_tags where user_id = caller for update;
  if found then
    if mine.tag = wanted then return wanted; end if;
    if mine.changed_at > now() - interval '30 days' then
      raise exception 'You can change your tag once every 30 days.';
    end if;
  end if;
  if exists (select 1 from public.retired_tags r where r.tag_key = public.tag_key(wanted)) then
    raise exception 'That tag isn''t available. Try another.';
  end if;

  insert into public.wallet_tags as t (user_id, tag) values (caller, wanted)
  on conflict (user_id) do update set tag = excluded.tag, changed_at = now();
  return wanted;
exception when unique_violation then
  raise exception 'That tag isn''t available. Try another.';
end;
$function$;

create function public.person_name(p_user_id uuid)
returns text language sql stable security definer set search_path to ''
as $function$
  select coalesce((select nullif(trim(full_name), '') from public.profiles where id = p_user_id), 'KwanPay user')
$function$;

-- Who a tag belongs to, so the sender can check the name first. Limited per
-- person, so tags can't be used to collect names.
create function public.find_tag(p_tag text)
returns table (tag text, full_name text, can_receive boolean)
language plpgsql security definer set search_path to ''
as $function$
declare
  caller uuid := auth.uid();
  wanted text := lower(regexp_replace(trim(coalesce(p_tag, '')), '^@', ''));
begin
  if caller is null then raise exception 'Sign in again to continue.'; end if;
  if (select l.limited from public.rate_limit_hit('find-tag:' || caller, 60, 600) l) then
    raise exception 'That''s a lot of searches. Wait a few minutes and try again.';
  end if;
  return query
    select t.tag, public.person_name(t.user_id),
      exists (select 1 from public.user_stellar_wallets w
              where w.user_id = t.user_id and w.address is not null and w.activated_at is not null)
    from public.wallet_tags t
    where t.tag = wanted and t.user_id <> caller;
end;
$function$;

-- 2. Asking for money ----------------------------------------------------

create table public.money_requests (
  id uuid primary key default gen_random_uuid(),
  requester uuid not null references auth.users (id) on delete cascade,
  payer uuid not null references auth.users (id) on delete cascade,
  amount numeric not null check (amount > 0 and amount <= 10000 and amount = round(amount, 2)),
  note text check (length(note) between 1 and 140),
  status text not null default 'open' check (status in ('open', 'paid', 'declined', 'cancelled')),
  created_at timestamptz not null default now(),
  expires_at timestamptz not null default now() + interval '7 days',
  settled_at timestamptz,
  check (requester <> payer)
);
create index money_requests_payer_idx on public.money_requests (payer, created_at desc);
create index money_requests_requester_idx on public.money_requests (requester, created_at desc);
alter table public.money_requests enable row level security;
revoke all on public.money_requests from public, anon, authenticated;
grant all on public.money_requests to service_role;

alter table public.notifications drop constraint notifications_kind_check;
alter table public.notifications add constraint notifications_kind_check check (kind in (
  'payment_received', 'payment_sent', 'transfer_received', 'payment_unmatched', 'system_alert',
  'money_requested', 'request_declined'));

create or replace function public.notification_amount(p_amount numeric, p_currency text)
returns text language sql immutable set search_path to ''
as $function$
  select case upper(p_currency) when 'GHS' then 'GH₵ ' else upper(p_currency) || ' ' end
    || to_char(p_amount, 'FM999,999,999,990.00');
$function$;

create function public.request_money(p_tag text, p_amount numeric, p_note text default null)
returns uuid language plpgsql security definer set search_path to ''
as $function$
declare
  caller uuid := auth.uid();
  my_tag text;
  other uuid;
  clean_note text := nullif(left(regexp_replace(trim(coalesce(p_note, '')), '\s+', ' ', 'g'), 140), '');
  new_id uuid;
begin
  if caller is null then raise exception 'Sign in again to continue.'; end if;
  select tag into my_tag from public.wallet_tags where user_id = caller;
  if my_tag is null then raise exception 'Choose your KwanPay tag first.'; end if;
  if not exists (select 1 from public.user_stellar_wallets w
                 where w.user_id = caller and w.address is not null and w.activated_at is not null) then
    raise exception 'Your wallet is being set up. Try again in a moment.';
  end if;
  if p_amount is null or p_amount <= 0 or p_amount > 10000 or p_amount <> round(p_amount, 2) then
    raise exception 'Enter an amount from 0.01 to 10,000.';
  end if;
  select user_id into other from public.wallet_tags
  where tag = lower(regexp_replace(trim(coalesce(p_tag, '')), '^@', ''));
  if other is null then raise exception 'Nobody has that tag. Check the spelling.'; end if;
  if other = caller then raise exception 'That''s your own tag.'; end if;

  -- One at a time per person asking, so the limits can't be raced.
  perform pg_advisory_xact_lock(hashtextextended('ask:' || caller, 0));
  if (select count(*) from public.money_requests
      where requester = caller and created_at > now() - interval '1 day') >= 20 then
    raise exception 'You''ve asked a lot of people today. Try again tomorrow.';
  end if;
  if (select count(*) from public.money_requests
      where requester = caller and payer = other and status = 'open' and expires_at > now()) >= 3 then
    raise exception 'They already have 3 requests from you. Wait for an answer first.';
  end if;
  if (select count(*) from public.money_requests
      where requester = caller and payer = other and status = 'declined'
        and settled_at > now() - interval '1 day') >= 3 then
    raise exception 'They''ve said no a few times. Try again tomorrow.';
  end if;

  insert into public.money_requests (requester, payer, amount, note)
  values (caller, other, p_amount, clean_note) returning id into new_id;
  insert into public.notifications (user_id, kind, title, body, reference)
  values (other, 'money_requested', '@' || my_tag || ' asks for ' || public.notification_amount(p_amount, 'USDC'),
    left(public.person_name(caller) || coalesce(': ' || clean_note, ' is asking you for money.'), 300), new_id::text);
  return new_id;
end;
$function$;

create function public.my_money_requests()
returns table (id uuid, incoming boolean, tag text, full_name text, amount numeric, note text,
               status text, created_at timestamptz, expires_at timestamptz)
language sql stable security definer set search_path to ''
as $function$
  select r.id, r.payer = auth.uid(), t.tag, public.person_name(o.other), r.amount, r.note,
    case when r.status = 'open' and r.expires_at <= now() then 'expired' else r.status end,
    r.created_at, r.expires_at
  from public.money_requests r
  cross join lateral (select case when r.payer = auth.uid() then r.requester else r.payer end as other) o
  left join public.wallet_tags t on t.user_id = o.other
  where auth.uid() in (r.payer, r.requester)
  order by r.created_at desc limit 50
$function$;

create function public.close_money_request(p_id uuid)
returns text language plpgsql security definer set search_path to ''
as $function$
declare
  caller uuid := auth.uid();
  r public.money_requests;
  new_status text;
begin
  if caller is null then raise exception 'Sign in again to continue.'; end if;
  select * into r from public.money_requests where id = p_id and caller in (payer, requester) for update;
  if not found then raise exception 'Request not found.'; end if;
  if r.status <> 'open' then return r.status; end if;
  if exists (select 1 from public.person_transfers where request_id = r.id and status = 'pending') then
    raise exception 'This is being paid right now.';
  end if;
  new_status := case when caller = r.payer then 'declined' else 'cancelled' end;
  update public.money_requests set status = new_status, settled_at = now() where id = r.id;
  if new_status = 'declined' then
    insert into public.notifications (user_id, kind, title, body, reference)
    values (r.requester, 'request_declined', 'Request declined',
      left(public.person_name(r.payer) || ' declined your request for ' || public.notification_amount(r.amount, 'USDC') || '.', 300),
      r.id::text) on conflict do nothing;
  end if;
  return new_status;
end;
$function$;

-- 3. Sending to a tag ----------------------------------------------------

create table public.person_transfers (
  reference text primary key,
  transaction_id uuid not null unique references public.transactions (id) on delete cascade,
  sender uuid not null references auth.users (id) on delete cascade,
  -- Null once they delete their account; the sender's record stays.
  receiver uuid references auth.users (id) on delete set null,
  amount numeric not null check (amount > 0),
  note text check (length(note) between 1 and 140),
  source text not null,
  destination text not null,
  request_id uuid references public.money_requests (id) on delete set null,
  status text not null default 'pending' check (status in ('pending', 'sent', 'failed')),
  tx_hash text unique check (tx_hash ~ '^[a-f0-9]{64}$'),
  last_try_at timestamptz not null default now(),
  created_at timestamptz not null default now(),
  check (sender <> receiver),
  check ((status = 'sent') = (tx_hash is not null))
);
create index person_transfers_sender_idx on public.person_transfers (sender, created_at desc);
create index person_transfers_receiver_idx on public.person_transfers (receiver);
create index person_transfers_pending_idx on public.person_transfers (last_try_at) where status = 'pending';
-- A request can have only one payment on its way or done.
create unique index person_transfers_request_idx on public.person_transfers (request_id) where status <> 'failed';
alter table public.person_transfers enable row level security;
revoke all on public.person_transfers from public, anon, authenticated;
grant all on public.person_transfers to service_role;

-- Records a send before money moves. may_send is true only when nothing can
-- still be in flight for this reference: a payment on the network expires
-- after 5 minutes, so a retry inside 6 only checks.
create function public.start_person_transfer(
  p_sender uuid, p_tag text, p_amount numeric, p_reference text, p_note text default null, p_request_id uuid default null)
returns table (transfer public.person_transfers, may_send boolean)
language plpgsql security definer set search_path to ''
as $function$
declare
  ref text := upper(trim(coalesce(p_reference, '')));
  clean_note text := nullif(left(regexp_replace(trim(coalesce(p_note, '')), '\s+', ' ', 'g'), 140), '');
  t public.person_transfers;
  req public.money_requests;
  them public.wallet_tags;
  from_address text;
  to_address text;
  txn_id uuid;
begin
  if ref !~ '^KWP-TXN-[A-Z0-9-]{6,80}$' then raise exception 'This payment is missing its reference.'; end if;
  perform pg_advisory_xact_lock(hashtextextended('send:' || p_sender, 0));

  select * into t from public.person_transfers where reference = ref for update;
  if found then
    if t.sender <> p_sender or t.amount is distinct from p_amount then
      raise exception 'This payment was already used. Start again.';
    end if;
    if t.status = 'pending' and t.last_try_at < now() - interval '6 minutes' then
      if public.wallet_is_held(p_sender) then
        raise exception 'Your wallet is on hold, so you can''t send or pay right now. Contact KwanPay for help.'
          using hint = 'wallet_on_hold';
      end if;
      update public.person_transfers set last_try_at = now() where reference = ref returning * into t;
      return query select t, true;
    else
      return query select t, false;
    end if;
    return;
  end if;

  if p_amount is null or p_amount <= 0 or p_amount > 10000 or p_amount <> round(p_amount, 2) then
    raise exception 'Enter an amount from 0.01 to 10,000.';
  end if;
  select * into them from public.wallet_tags
  where tag = lower(regexp_replace(trim(coalesce(p_tag, '')), '^@', ''));
  if not found then raise exception 'Nobody has that tag. Check the spelling.'; end if;
  if them.user_id = p_sender then raise exception 'That''s your own tag.'; end if;

  if p_request_id is not null then
    select * into req from public.money_requests where id = p_request_id for update;
    if not found or req.payer <> p_sender or req.requester <> them.user_id or req.amount <> p_amount then
      raise exception 'This doesn''t match the request.';
    end if;
    if req.status <> 'open' or req.expires_at <= now() then
      raise exception 'This request is no longer open.';
    end if;
  end if;

  select w.address into from_address from public.user_stellar_wallets w
  where w.user_id = p_sender and w.activated_at is not null;
  if from_address is null then raise exception 'Your wallet is being set up. Try again in a moment.'; end if;
  select w.address into to_address from public.user_stellar_wallets w
  where w.user_id = them.user_id and w.activated_at is not null;
  if to_address is null then raise exception 'They haven''t set up their wallet yet, so they can''t receive money.'; end if;

  if exists (select 1 from public.person_transfers where sender = p_sender and status = 'pending') then
    raise exception 'Your last payment is still being confirmed. Wait a moment, then try again.';
  end if;

  -- The wallet-hold check runs on this insert.
  insert into public.transactions (wallet_id, type, amount, currency, status, description, reference, provider)
  values (p_sender, 'Send', p_amount, 'USDC', 'Pending',
    public.person_name(them.user_id) || ' · @' || them.tag || coalesce(' · ' || clean_note, ''),
    ref, 'stellar_testnet') returning id into txn_id;
  insert into public.person_transfers (reference, transaction_id, sender, receiver, amount, note, source, destination, request_id)
  values (ref, txn_id, p_sender, them.user_id, p_amount, clean_note, from_address, to_address, p_request_id)
  returning * into t;
  return query select t, true;
exception when unique_violation then
  raise exception 'This is already being paid.';
end;
$function$;

-- After the payment was checked on the network.
create function public.complete_person_transfer(p_reference text, p_tx_hash text)
returns void language plpgsql security definer set search_path to ''
as $function$
declare
  t public.person_transfers;
  hash text := lower(trim(p_tx_hash));
  sender_tag text;
begin
  select * into t from public.person_transfers where reference = upper(trim(p_reference)) for update;
  if not found then raise exception 'Transfer not found'; end if;
  if t.status = 'sent' and t.tx_hash = hash then return; end if;
  if t.status <> 'pending' then raise exception 'Transfer is already %', t.status; end if;

  update public.person_transfers set status = 'sent', tx_hash = hash where reference = t.reference;
  update public.transactions set status = 'Completed', provider_reference = hash where reference = t.reference;
  select tag into sender_tag from public.wallet_tags where user_id = t.sender;
  if t.receiver is not null then
    insert into public.transactions (wallet_id, type, amount, currency, status, description, reference, provider, provider_reference)
    values (t.receiver, 'Receive', t.amount, 'USDC', 'Completed',
      public.person_name(t.sender) || coalesce(' · @' || sender_tag, '') || coalesce(' · ' || t.note, ''),
      t.reference || '-R', 'stellar_testnet', t.reference);
  end if;
  if t.request_id is not null then
    update public.money_requests set status = 'paid', settled_at = now() where id = t.request_id;
  end if;
end;
$function$;

-- Only when the payment certainly did not and cannot happen. The payment
-- worker passes p_only_old, so it can't fail one that was just retried.
create function public.fail_person_transfer(p_reference text, p_only_old boolean default false)
returns void language plpgsql security definer set search_path to ''
as $function$
begin
  update public.person_transfers set status = 'failed'
  where reference = upper(trim(p_reference)) and status = 'pending'
    and (not p_only_old or last_try_at < now() - interval '6 minutes');
  if found then
    update public.transactions set status = 'Failed' where reference = upper(trim(p_reference));
  end if;
end;
$function$;

-- Sends whose answer was lost: old enough that they have landed or expired.
create function public.person_transfers_due()
returns setof public.person_transfers language sql stable security definer set search_path to ''
as $function$
  select * from public.person_transfers
  where status = 'pending' and last_try_at < now() - interval '6 minutes'
  order by last_try_at limit 20
$function$;

create or replace function public.payment_worker_tick()
returns void language plpgsql security definer set search_path to ''
as $function$
begin
  if exists (select 1 from public.payment_requests_due())
     or exists (select 1 from public.person_transfers_due())
     or exists (select 1 from public.notifications_unsent()) then
    perform public.call_payment_worker();
  end if;
end;
$function$;

create function public.recent_people()
returns table (tag text, full_name text) language sql stable security definer set search_path to ''
as $function$
  select w.tag, public.person_name(w.user_id)
  from (select receiver, max(created_at) as at from public.person_transfers
        where sender = auth.uid() and status = 'sent' group by receiver) p
  join public.wallet_tags w on w.user_id = p.receiver
  order by p.at desc limit 3
$function$;

-- Says who the money came from.
create or replace function public.notify_transaction()
returns trigger language plpgsql security definer set search_path to ''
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
      case when new.provider = 'stellar_testnet'
        then left('From ' || new.description || '.', 300)
        else 'From another KwanPay user.' end,
      new.reference
    ) on conflict do nothing;
  end if;
  return null;
exception when others then
  raise warning 'notify_transaction failed for %: %', new.reference, sqlerrm;
  return null;
end;
$function$;

-- 4. Who may call what ---------------------------------------------------

revoke all on function public.tag_key(text), public.retire_tag(), public.tag_is_reserved(text), public.set_my_tag(text),
  public.person_name(uuid), public.find_tag(text), public.request_money(text, numeric, text), public.my_money_requests(),
  public.close_money_request(uuid), public.start_person_transfer(uuid, text, numeric, text, text, uuid),
  public.complete_person_transfer(text, text), public.fail_person_transfer(text, boolean), public.person_transfers_due(),
  public.recent_people() from public, anon, authenticated;
grant execute on function public.set_my_tag(text), public.find_tag(text), public.request_money(text, numeric, text),
  public.my_money_requests(), public.close_money_request(uuid), public.recent_people() to authenticated;
grant execute on function public.tag_key(text), public.start_person_transfer(uuid, text, numeric, text, text, uuid),
  public.complete_person_transfer(text, text), public.fail_person_transfer(text, boolean), public.person_transfers_due() to service_role;

-- Trips: a business lists what a customer is buying (tour, stay, driver,
-- meals), shares one link, and is paid a deposit and then the balance.
--
-- A trip never holds money. Each payment is an ordinary payment request, so
-- the wallet server, receipts, notifications and statements work as before.

create table public.trips (
  id uuid primary key default gen_random_uuid(),
  -- In the link. Long and random, because having it is what lets you look.
  code text not null unique check (code ~ '^[A-HJ-NP-Z2-9]{10}$'),
  business_id uuid not null references public.businesses (id) on delete cascade,
  title text not null check (length(title) between 2 and 80),
  customer text check (length(customer) between 1 and 80),
  note text check (length(note) between 1 and 500),
  starts_on date,
  -- [{"kind", "title", "amount"}], checked by create_trip.
  items jsonb not null check (jsonb_typeof(items) = 'array'),
  total numeric(14, 2) not null check (total > 0 and total <= 100000),
  -- 0 means it is paid in one go.
  deposit numeric(14, 2) not null default 0 check (deposit >= 0 and deposit < total),
  cancelled_at timestamptz,
  created_at timestamptz not null default now()
);
create index trips_business_idx on public.trips (business_id, created_at desc);
alter table public.trips enable row level security;
revoke all on public.trips from anon, authenticated;
comment on table public.trips is 'What a business is selling to one customer or group. Read and changed only through functions.';
comment on column public.trips.customer is 'Who it is for, seen only by the business.';

-- People who opened the link in the app, so they can find the trip again.
create table public.trip_guests (
  trip_id uuid not null references public.trips (id) on delete cascade,
  user_id uuid not null references auth.users (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (trip_id, user_id)
);
create index trip_guests_user_idx on public.trip_guests (user_id);
alter table public.trip_guests enable row level security;
revoke all on public.trip_guests from anon, authenticated;

alter table public.payment_requests
  add column trip_id uuid references public.trips (id) on delete set null,
  add column trip_part text check (trip_part in ('deposit', 'balance', 'full'));
-- One code for each part, so nobody can pay the same part twice.
create unique index payment_requests_trip_part_idx
  on public.payment_requests (trip_id, trip_part) where trip_id is not null and status <> 'cancelled';

alter table public.notifications drop constraint notifications_kind_check;
alter table public.notifications add constraint notifications_kind_check check (kind in (
  'payment_received', 'payment_sent', 'transfer_received', 'payment_unmatched', 'system_alert',
  'money_requested', 'request_declined', 'trip_cancelled'));

-- ── Reading a trip ───────────────────────────────────────────────────────

-- What is still to pay: the deposit first, then the rest.
create function public.trip_due(p_trip public.trips, out part text, out amount numeric)
language plpgsql stable security definer set search_path to ''
as $function$
declare
  paid text[];
begin
  select coalesce(array_agg(r.trip_part), '{}') into paid
  from public.payment_requests r where r.trip_id = p_trip.id and r.status = 'paid';
  if p_trip.deposit = 0 then
    if not 'full' = any (paid) then part := 'full'; amount := p_trip.total; end if;
  elsif not 'deposit' = any (paid) then
    part := 'deposit'; amount := p_trip.deposit;
  elsif not 'balance' = any (paid) then
    part := 'balance'; amount := p_trip.total - p_trip.deposit;
  end if;
end;
$function$;

-- A trip as [p_viewer] may see it. Null p_viewer: someone with the link.
create function public.trip_view(p_trip public.trips, p_viewer uuid)
returns jsonb
language plpgsql stable security definer set search_path to ''
as $function$
declare
  business public.businesses;
  due record;
  paid jsonb;
  mine boolean;
begin
  select * into business from public.businesses where id = p_trip.business_id;
  mine := coalesce(business.owner_id = p_viewer, false);
  select * into due from public.trip_due(p_trip);
  select coalesce(jsonb_agg(jsonb_build_object('part', r.trip_part, 'amount', r.amount, 'paid_at', r.paid_at)
    order by r.paid_at), '[]') into paid
  from public.payment_requests r where r.trip_id = p_trip.id and r.status = 'paid';
  return jsonb_build_object(
    'code', p_trip.code,
    'title', p_trip.title,
    'customer', case when mine then p_trip.customer end,
    'note', p_trip.note,
    'starts_on', p_trip.starts_on,
    'items', p_trip.items,
    'total', p_trip.total,
    'deposit', p_trip.deposit,
    'payments', paid,
    'due_part', case when p_trip.cancelled_at is null then due.part end,
    'due_amount', case when p_trip.cancelled_at is null then due.amount end,
    'cancelled', p_trip.cancelled_at is not null,
    'business_name', business.display_name,
    'business_category', business.category,
    'business_city', business.city,
    'business_country', business.country,
    'business_active', business.status = 'approved' and business.stellar_receiving_key is not null,
    'mine', mine,
    'created_at', p_trip.created_at);
end;
$function$;

-- For the web page behind the link. The website limits how often it is asked.
create function public.public_trip(p_code text)
returns jsonb
language sql stable security definer set search_path to ''
as $function$
  select public.trip_view(t, null) from public.trips t where t.code = upper(trim(p_code))
$function$;

-- Opens a link in the app, and keeps the trip in that person's list. Null if
-- there is no such trip: raising would also undo the count of tries.
create function public.open_trip(p_code text)
returns jsonb
language plpgsql security definer set search_path to ''
as $function$
declare
  me uuid := auth.uid();
  trip public.trips;
begin
  if me is null then raise exception 'Not authenticated'; end if;
  if (select limited from public.rate_limit_hit('open-trip:' || me, 120, 600)) then
    raise exception 'That''s a lot of tries. Wait a few minutes.';
  end if;
  select * into trip from public.trips where code = upper(trim(p_code));
  if not found then return null; end if;
  if not exists (select 1 from public.businesses b where b.id = trip.business_id and b.owner_id = me) then
    insert into public.trip_guests (trip_id, user_id) values (trip.id, me) on conflict do nothing;
  end if;
  return public.trip_view(trip, me);
end;
$function$;

-- Trips this person sells, and trips they are going on. Newest first.
create function public.my_trips()
returns setof jsonb
language sql stable security definer set search_path to ''
as $function$
  select public.trip_view(t, auth.uid()) from public.trips t
  where auth.uid() is not null and (
    exists (select 1 from public.businesses b where b.id = t.business_id and b.owner_id = auth.uid())
    or exists (select 1 from public.trip_guests g where g.trip_id = t.id and g.user_id = auth.uid()))
  order by t.created_at desc
  limit 100
$function$;

-- ── The business ─────────────────────────────────────────────────────────

create function public.create_trip(
  p_title text,
  p_items jsonb,
  p_deposit numeric default 0,
  p_starts_on date default null,
  p_customer text default null,
  p_note text default null
)
returns jsonb
language plpgsql security definer set search_path to ''
as $function$
declare
  me uuid := auth.uid();
  business public.businesses;
  trip public.trips;
  item jsonb;
  clean jsonb := '[]';
  sum numeric := 0;
  price numeric;
  what text;
  deposit numeric := coalesce(p_deposit, 0);
  title text := trim(coalesce(p_title, ''));
  bytes bytea := extensions.gen_random_bytes(10);
begin
  if me is null then raise exception 'Not authenticated'; end if;
  select * into business from public.businesses where owner_id = me;
  if not found then raise exception 'Register your business first'; end if;
  if business.status = 'suspended' then
    raise exception 'Your business is suspended. Contact KwanPay to restore payments';
  end if;
  if business.status <> 'approved' then raise exception 'Your business is not approved yet'; end if;
  if business.stellar_receiving_key is null then
    raise exception 'Your account is still being set up. Try again in a moment.';
  end if;
  if (select limited from public.rate_limit_hit('new-trip:' || me, 60, 3600)) then
    raise exception 'That''s a lot of trips at once. Try again in an hour.';
  end if;

  if length(title) not between 2 and 80 then raise exception 'Give the trip a name of up to 80 letters'; end if;
  if length(trim(coalesce(p_customer, ''))) > 80 then raise exception 'Use up to 80 letters for who it is for'; end if;
  if length(trim(coalesce(p_note, ''))) > 500 then raise exception 'Use up to 500 letters for the note'; end if;
  -- A day's grace, because the date is the business's own.
  if p_starts_on < current_date - 1 then raise exception 'That date has passed'; end if;
  if p_items is null or jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) not between 1 and 12 then
    raise exception 'Add between 1 and 12 things to the trip';
  end if;
  for item in select * from jsonb_array_elements(p_items) loop
    what := trim(coalesce(item ->> 'title', ''));
    if length(what) not between 1 and 80 then raise exception 'Name everything in the trip, in up to 80 letters'; end if;
    if coalesce(item ->> 'kind', '') not in ('tour', 'stay', 'driver', 'meals', 'other') then
      raise exception 'Choose what kind of thing "%" is', what;
    end if;
    if jsonb_typeof(item -> 'amount') is distinct from 'number' then raise exception 'Enter a price for "%"', what; end if;
    price := (item ->> 'amount')::numeric;
    if price <= 0 or price > 100000 or price <> round(price, 2) then raise exception 'Enter a price for "%", like 25.00', what; end if;
    sum := sum + price;
    clean := clean || jsonb_build_object('kind', item ->> 'kind', 'title', what, 'amount', price);
  end loop;
  if sum > 100000 then raise exception 'A trip can cost up to 100,000 USDC'; end if;
  if deposit < 0 or deposit >= sum or deposit <> round(deposit, 2) then
    raise exception 'The deposit must be less than the total';
  end if;

  insert into public.trips (code, business_id, title, customer, note, starts_on, items, total, deposit)
  values (
    (select string_agg(substr('ABCDEFGHJKLMNPQRSTUVWXYZ23456789', get_byte(bytes, i) % 32 + 1, 1), '')
     from generate_series(0, 9) i),
    business.id, title, nullif(trim(coalesce(p_customer, '')), ''), nullif(trim(coalesce(p_note, '')), ''),
    p_starts_on, clean, sum, deposit)
  returning * into trip;
  return public.trip_view(trip, me);
end;
$function$;

-- Stops the link taking money. Anything already paid is with the business,
-- which returns it. Everyone who opened the trip is told.
create function public.cancel_trip(p_code text)
returns jsonb
language plpgsql security definer set search_path to ''
as $function$
declare
  me uuid := auth.uid();
  trip public.trips;
  business public.businesses;
begin
  select t.* into trip from public.trips t join public.businesses b on b.id = t.business_id
  where t.code = upper(trim(p_code)) and b.owner_id = me for update of t;
  if not found then raise exception 'We couldn''t find that trip'; end if;
  if trip.cancelled_at is not null then return public.trip_view(trip, me); end if;
  perform 1 from public.payment_requests where trip_id = trip.id for update;
  if exists (select 1 from public.payment_requests
             where trip_id = trip.id and status = 'open' and paying_until > now()) then
    raise exception 'A payment is in progress. Try again in a moment.';
  end if;
  update public.payment_requests set status = 'cancelled' where trip_id = trip.id and status = 'open';
  update public.trips set cancelled_at = now() where id = trip.id returning * into trip;
  select * into business from public.businesses where id = trip.business_id;
  insert into public.notifications (user_id, kind, title, body, reference)
  select g.user_id, 'trip_cancelled', 'Trip cancelled',
    left(business.display_name || ' cancelled ' || trip.title || '.', 300), trip.code
  from public.trip_guests g where g.trip_id = trip.id
  on conflict do nothing;
  return public.trip_view(trip, me);
end;
$function$;

-- ── Paying ───────────────────────────────────────────────────────────────

-- The payment code for whatever is due now. The same part always gives the
-- same code, made current again if it had run out.
create function public.trip_payment_code(p_code text)
returns text
language plpgsql security definer set search_path to ''
as $function$
declare
  me uuid := auth.uid();
  trip public.trips;
  business public.businesses;
  request public.payment_requests;
  due record;
  ref text;
  memo text;
  descr text;
begin
  if me is null then raise exception 'Not authenticated'; end if;
  select * into trip from public.trips where code = upper(trim(p_code)) for update;
  if not found then raise exception 'We couldn''t find that trip'; end if;
  if trip.cancelled_at is not null then raise exception 'This trip was cancelled'; end if;
  select * into business from public.businesses where id = trip.business_id;
  if business.owner_id = me then raise exception 'This is your own trip'; end if;
  if business.status <> 'approved' or business.stellar_receiving_key is null then
    raise exception 'This business is not taking payments right now.';
  end if;
  -- Wait for a payment that is being recorded this moment, then look.
  perform 1 from public.payment_requests where trip_id = trip.id for update;
  select * into due from public.trip_due(trip);
  if due.part is null then raise exception 'This trip is already paid'; end if;

  select * into request from public.payment_requests
  where trip_id = trip.id and trip_part = due.part and status = 'open';
  if found then
    if request.paying_until > now() and request.paying_by is distinct from me then
      raise exception 'Someone is already paying this. Try again in a moment.';
    end if;
    if request.destination = business.stellar_receiving_key then
      update public.payment_requests set expires_at = now() + interval '30 minutes' where id = request.id;
      return request.reference;
    end if;
    -- The business is paid somewhere else now.
    update public.payment_requests set status = 'cancelled' where id = request.id;
  end if;

  ref := 'KWP-REQ-' || upper(encode(extensions.gen_random_bytes(8), 'hex'));
  memo := encode(extensions.digest(ref, 'sha256'), 'base64');
  descr := case due.part when 'deposit' then 'Deposit · ' when 'balance' then 'Balance · ' else '' end || trip.title;
  insert into public.payment_requests (
    business_id, reference, amount, destination, description, memo_hash, sep7_uri, expires_at, trip_id, trip_part
  ) values (
    business.id, ref, due.amount, business.stellar_receiving_key, descr, memo,
    'web+stellar:pay?destination=' || business.stellar_receiving_key
      || '&amount=' || to_char(due.amount, 'FM9999990.00')
      || '&asset_code=USDC&asset_issuer=' || public.kwanpay_usdc_issuer()
      || '&memo=' || public.kwanpay_urlencode(memo) || '&memo_type=MEMO_HASH'
      || '&msg=' || public.kwanpay_urlencode(descr),
    now() + interval '30 minutes', trip.id, due.part);
  return ref;
end;
$function$;

revoke all on function public.trip_due(public.trips), public.trip_view(public.trips, uuid), public.public_trip(text),
  public.open_trip(text), public.my_trips(), public.create_trip(text, jsonb, numeric, date, text, text),
  public.cancel_trip(text), public.trip_payment_code(text) from public, anon, authenticated;
grant execute on function public.public_trip(text) to service_role;
grant execute on function public.open_trip(text), public.my_trips(), public.create_trip(text, jsonb, numeric, date, text, text),
  public.cancel_trip(text), public.trip_payment_code(text) to authenticated;

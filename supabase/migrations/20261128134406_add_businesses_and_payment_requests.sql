-- Merchant payments, part 1: self-onboarded businesses and SEP-7 payment
-- requests (Instawards follow-on, Deliverable 2). Design:
-- docs/MERCHANT_PAYMENTS.md. Testnet only.
--
-- Clients never write these tables directly; every change goes through a
-- function below, which checks who is calling and what state the row is in.

-- ── Helpers ──────────────────────────────────────────────────────────────

-- Circle's USDC issuer on Stellar Testnet.
create function public.kwanpay_usdc_issuer()
returns text
language sql
immutable
set search_path = ''
as $$ select 'GBBD47IF6LWK7P7MDEVSCWR7DPUWV3NY3DTQEVFL4NAT4AQH3ZLLFLA5'::text $$;

-- RFC 3986 percent-encoding for SEP-7 query values (UTF-8, unreserved kept).
create function public.kwanpay_urlencode(p_value text)
returns text
language plpgsql
immutable
set search_path = ''
as $$
declare
  bytes bytea := convert_to(coalesce(p_value, ''), 'UTF8');
  out text := '';
  b int;
begin
  for i in 0 .. length(bytes) - 1 loop
    b := get_byte(bytes, i);
    if (b between 48 and 57) or (b between 65 and 90) or (b between 97 and 122)
       or b in (45, 46, 95, 126) then
      out := out || chr(b);
    else
      out := out || '%' || upper(lpad(to_hex(b), 2, '0'));
    end if;
  end loop;
  return out;
end;
$$;

-- ── Businesses ───────────────────────────────────────────────────────────

create table public.businesses (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null unique references auth.users (id) on delete cascade,
  display_name text not null check (length(trim(display_name)) between 2 and 80),
  legal_name text check (legal_name is null or length(trim(legal_name)) between 2 and 120),
  category text not null
    check (category in ('accommodation', 'transport', 'tours', 'experiences', 'food', 'other')),
  country text not null check (country ~ '^[A-Z]{2}$'),
  city text check (city is null or length(trim(city)) between 2 and 80),
  contact_email text not null check (contact_email ~* '^[^@\s]+@[^@\s]+\.[^@\s]+$'),
  contact_phone text check (contact_phone is null or contact_phone ~ '^\+?[0-9 ]{7,20}$'),
  website text check (website is null or website ~* '^https?://'),
  status text not null default 'pending'
    check (status in ('pending', 'approved', 'rejected', 'suspended')),
  review_note text,
  reviewed_by uuid references public.admin_users (id) on delete set null,
  reviewed_at timestamptz,
  stellar_receiving_key text unique check (stellar_receiving_key is null or stellar_receiving_key ~ '^G[A-Z2-7]{55}$'),
  receiving_key_source text check (receiving_key_source in ('provided', 'kwanpay')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (status <> 'rejected' or review_note is not null),
  check ((stellar_receiving_key is null) = (receiving_key_source is null))
);

create index businesses_review_queue_idx on public.businesses (created_at) where status = 'pending';

alter table public.businesses enable row level security;
create policy "Owners can view their business" on public.businesses
  for select to authenticated using (owner_id = (select auth.uid()));
revoke insert, update, delete on public.businesses from anon, authenticated;

-- ── Payment requests ─────────────────────────────────────────────────────

create table public.payment_requests (
  id uuid primary key default gen_random_uuid(),
  business_id uuid not null references public.businesses (id) on delete cascade,
  reference text not null unique check (reference ~ '^KWP-REQ-[A-F0-9]{16}$'),
  amount numeric(14, 2) not null check (amount > 0 and amount <= 100000),
  asset_code text not null default 'USDC' check (asset_code = 'USDC'),
  asset_issuer text not null default public.kwanpay_usdc_issuer(),
  destination text not null check (destination ~ '^G[A-Z2-7]{55}$'),
  description text check (description is null or length(description) <= 300),
  booking_reference text check (booking_reference is null or booking_reference ~ '^[A-Z0-9-]{3,40}$'),
  memo_hash text not null unique,
  sep7_uri text not null,
  status text not null default 'open' check (status in ('open', 'paid', 'cancelled')),
  expires_at timestamptz not null,
  paid_tx_hash text unique check (paid_tx_hash is null or paid_tx_hash ~ '^[a-f0-9]{64}$'),
  paid_by uuid references auth.users (id) on delete set null,
  paid_at timestamptz,
  created_at timestamptz not null default now(),
  check ((status = 'paid') = (paid_tx_hash is not null))
);

create index payment_requests_business_idx on public.payment_requests (business_id, created_at desc);

alter table public.payment_requests enable row level security;
create policy "Business owners can view their requests" on public.payment_requests
  for select to authenticated using (
    exists (
      select 1 from public.businesses b
      where b.id = payment_requests.business_id and b.owner_id = (select auth.uid())
    )
  );
revoke insert, update, delete on public.payment_requests from anon, authenticated;

-- What an open request reads as, accounting for expiry.
create function public.payment_request_status(p_status text, p_expires_at timestamptz)
returns text
language sql
stable
set search_path = ''
as $$ select case when p_status = 'open' and p_expires_at <= now() then 'expired' else p_status end $$;

-- ── Business functions ───────────────────────────────────────────────────

create function public.register_business(
  p_display_name text,
  p_category text,
  p_country text,
  p_contact_email text,
  p_legal_name text default null,
  p_city text default null,
  p_contact_phone text default null,
  p_website text default null,
  p_stellar_receiving_key text default null
)
returns public.businesses
language plpgsql
security definer
set search_path = ''
as $$
declare
  caller uuid := auth.uid();
  key text := nullif(upper(trim(coalesce(p_stellar_receiving_key, ''))), '');
  result public.businesses;
begin
  if caller is null then
    raise exception 'Not authenticated';
  end if;
  if exists (select 1 from public.businesses where owner_id = caller) then
    raise exception 'This account already has a business';
  end if;
  if key is not null and key !~ '^G[A-Z2-7]{55}$' then
    raise exception 'That is not a valid Stellar public key (it starts with G and has 56 characters)';
  end if;

  insert into public.businesses (
    owner_id, display_name, legal_name, category, country, city,
    contact_email, contact_phone, website, stellar_receiving_key, receiving_key_source
  ) values (
    caller, trim(p_display_name), nullif(trim(coalesce(p_legal_name, '')), ''),
    lower(trim(p_category)), upper(trim(p_country)), nullif(trim(coalesce(p_city, '')), ''),
    lower(trim(p_contact_email)), nullif(trim(coalesce(p_contact_phone, '')), ''),
    nullif(trim(coalesce(p_website, '')), ''), key,
    case when key is null then null else 'provided' end
  )
  returning * into result;

  return result;
end;
$$;
revoke execute on function public.register_business(text, text, text, text, text, text, text, text, text) from public, anon;
grant execute on function public.register_business(text, text, text, text, text, text, text, text, text) to authenticated;

-- Admin site only (service role); records which admin decided.
create function public.admin_review_business(
  p_admin_id uuid,
  p_business_id uuid,
  p_decision text,
  p_note text default null
)
returns public.businesses
language plpgsql
security definer
set search_path = ''
as $$
declare
  business public.businesses;
  decision text := lower(trim(p_decision));
  next_status text;
begin
  if not exists (
    select 1 from public.admin_users
    where id = p_admin_id and is_active and role in ('operator', 'admin', 'owner')
  ) then
    raise exception 'Not allowed to review businesses';
  end if;

  select * into business from public.businesses where id = p_business_id for update;
  if not found then
    raise exception 'Business not found';
  end if;

  next_status := case decision
    when 'approve' then 'approved'
    when 'reject' then 'rejected'
    when 'suspend' then 'suspended'
    else null end;
  if next_status is null then
    raise exception 'Decision must be approve, reject or suspend';
  end if;
  if next_status = 'approved' and business.status not in ('pending', 'suspended') then
    raise exception 'Only pending or suspended businesses can be approved';
  end if;
  if next_status = 'rejected' and business.status <> 'pending' then
    raise exception 'Only pending businesses can be rejected';
  end if;
  if next_status = 'suspended' and business.status <> 'approved' then
    raise exception 'Only approved businesses can be suspended';
  end if;
  if next_status in ('rejected', 'suspended') and coalesce(trim(p_note), '') = '' then
    raise exception 'Give the business a reason';
  end if;

  update public.businesses
  set status = next_status,
      review_note = nullif(trim(coalesce(p_note, '')), ''),
      reviewed_by = p_admin_id,
      reviewed_at = now(),
      updated_at = now()
  where id = p_business_id
  returning * into business;

  return business;
end;
$$;
revoke execute on function public.admin_review_business(uuid, uuid, text, text) from public, anon, authenticated;
grant execute on function public.admin_review_business(uuid, uuid, text, text) to service_role;

-- ── Payment request functions ────────────────────────────────────────────

create function public.create_payment_request(
  p_amount numeric,
  p_description text default null,
  p_booking_reference text default null,
  p_expires_in_minutes int default 30
)
returns public.payment_requests
language plpgsql
security definer
set search_path = ''
as $$
declare
  caller uuid := auth.uid();
  business public.businesses;
  ref text;
  memo text;
  booking text := nullif(upper(regexp_replace(coalesce(p_booking_reference, ''), '\s', '', 'g')), '');
  descr text := nullif(trim(coalesce(p_description, '')), '');
  uri text;
  result public.payment_requests;
begin
  if caller is null then
    raise exception 'Not authenticated';
  end if;

  select * into business from public.businesses where owner_id = caller;
  if not found then
    raise exception 'Register your business first';
  end if;
  if business.status <> 'approved' then
    raise exception 'Your business is not approved yet';
  end if;
  if business.stellar_receiving_key is null then
    raise exception 'Your business has no Stellar receiving account yet';
  end if;
  if p_amount is null or p_amount <= 0 or p_amount > 100000 then
    raise exception 'Enter an amount between 0.01 and 100,000';
  end if;
  if p_amount <> round(p_amount, 2) then
    raise exception 'Amount can have at most two decimal places';
  end if;
  if p_expires_in_minutes is null or p_expires_in_minutes < 5 or p_expires_in_minutes > 10080 then
    raise exception 'A request must last between 5 minutes and 7 days';
  end if;

  ref := 'KWP-REQ-' || upper(encode(extensions.gen_random_bytes(8), 'hex'));
  memo := encode(extensions.digest(ref, 'sha256'), 'base64');
  uri := 'web+stellar:pay'
    || '?destination=' || business.stellar_receiving_key
    || '&amount=' || to_char(p_amount, 'FM9999990.00')
    || '&asset_code=USDC'
    || '&asset_issuer=' || public.kwanpay_usdc_issuer()
    || '&memo=' || public.kwanpay_urlencode(memo)
    || '&memo_type=MEMO_HASH'
    || case when descr is null then '' else '&msg=' || public.kwanpay_urlencode(descr) end;

  insert into public.payment_requests (
    business_id, reference, amount, destination, description, booking_reference,
    memo_hash, sep7_uri, expires_at
  ) values (
    business.id, ref, p_amount, business.stellar_receiving_key, descr, booking,
    memo, uri, now() + make_interval(mins => p_expires_in_minutes)
  )
  returning * into result;

  return result;
end;
$$;
revoke execute on function public.create_payment_request(numeric, text, text, int) from public, anon;
grant execute on function public.create_payment_request(numeric, text, text, int) to authenticated;

create function public.cancel_payment_request(p_request_id uuid)
returns public.payment_requests
language plpgsql
security definer
set search_path = ''
as $$
declare
  request public.payment_requests;
begin
  select r.* into request
  from public.payment_requests r
  join public.businesses b on b.id = r.business_id
  where r.id = p_request_id and b.owner_id = auth.uid()
  for update of r;

  if not found then
    raise exception 'Payment request not found';
  end if;
  if public.payment_request_status(request.status, request.expires_at) <> 'open' then
    raise exception 'Only open requests can be cancelled';
  end if;

  update public.payment_requests set status = 'cancelled'
  where id = p_request_id
  returning * into request;
  return request;
end;
$$;
revoke execute on function public.cancel_payment_request(uuid) from public, anon;
grant execute on function public.cancel_payment_request(uuid) to authenticated;

-- What a paying traveler sees after scanning: found by the memo in the QR
-- (or the reference), and only the fields needed to pay.
create function public.get_payment_request_for_payer(p_memo_or_reference text)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  key text := trim(coalesce(p_memo_or_reference, ''));
  request public.payment_requests;
  business public.businesses;
begin
  if auth.uid() is null then
    raise exception 'Not authenticated';
  end if;

  select * into request from public.payment_requests
  where memo_hash = key or reference = upper(key)
  limit 1;
  if not found then
    raise exception 'Payment request not found';
  end if;

  select * into business from public.businesses where id = request.business_id;

  return jsonb_build_object(
    'reference', request.reference,
    'business_name', business.display_name,
    'business_category', business.category,
    'business_city', business.city,
    'business_country', business.country,
    'business_active', business.status = 'approved',
    'amount', request.amount,
    'asset_code', request.asset_code,
    'asset_issuer', request.asset_issuer,
    'destination', request.destination,
    'description', request.description,
    'booking_reference', request.booking_reference,
    'memo_hash', request.memo_hash,
    'status', public.payment_request_status(request.status, request.expires_at),
    'expires_at', request.expires_at
  );
end;
$$;
revoke execute on function public.get_payment_request_for_payer(text) from public, anon;
grant execute on function public.get_payment_request_for_payer(text) to authenticated;

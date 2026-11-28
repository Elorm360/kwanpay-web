-- Merchant payments, week 2 (Instawards follow-on, Deliverable 2).
--
-- 1. Businesses approved without their own Stellar key get a receiving
--    wallet from DFNS, opened on Stellar by KwanPay's sponsor (CAP-33).
--    Written only by the dfns-wallet Edge Function (service role).
-- 2. mark_payment_request_paid: the only way a request becomes paid,
--    called by dfns-wallet after it has checked the payment on Horizon.
-- 3. A suspended business is told it is suspended, not "not approved yet".

alter table public.businesses
  add column receiving_wallet_id text unique,
  add column receiving_activation_tx_hash text
    check (receiving_activation_tx_hash is null or receiving_activation_tx_hash ~ '^[a-f0-9]{64}$'),
  add constraint businesses_kwanpay_wallet_check
    check (receiving_key_source is distinct from 'kwanpay' or receiving_wallet_id is not null);

-- Service role only: record the DFNS receiving wallet for an approved
-- business that has no receiving key yet. Idempotent for the same wallet.
create function public.set_business_receiving_wallet(
  p_business_id uuid,
  p_wallet_id text,
  p_address text,
  p_activation_tx_hash text default null
)
returns public.businesses
language plpgsql
security definer
set search_path = ''
as $$
declare
  business public.businesses;
begin
  select * into business from public.businesses where id = p_business_id for update;
  if not found then
    raise exception 'Business not found';
  end if;
  if business.receiving_wallet_id = p_wallet_id then
    return business;
  end if;
  if business.stellar_receiving_key is not null then
    raise exception 'This business already has a receiving account';
  end if;
  if p_address !~ '^G[A-Z2-7]{55}$' then
    raise exception 'Invalid Stellar address';
  end if;

  update public.businesses
  set stellar_receiving_key = p_address,
      receiving_key_source = 'kwanpay',
      receiving_wallet_id = p_wallet_id,
      receiving_activation_tx_hash = p_activation_tx_hash,
      updated_at = now()
  where id = p_business_id
  returning * into business;
  return business;
end;
$$;
revoke execute on function public.set_business_receiving_wallet(uuid, text, text, text) from public, anon, authenticated;
grant execute on function public.set_business_receiving_wallet(uuid, text, text, text) to service_role;

-- Service role only: mark an open, unexpired request paid once dfns-wallet
-- has verified the Stellar payment. Repeating with the same hash is a no-op.
create function public.mark_payment_request_paid(
  p_reference text,
  p_tx_hash text,
  p_payer uuid
)
returns public.payment_requests
language plpgsql
security definer
set search_path = ''
as $$
declare
  request public.payment_requests;
  hash text := lower(trim(p_tx_hash));
begin
  select * into request from public.payment_requests
  where reference = upper(trim(p_reference))
  for update;
  if not found then
    raise exception 'Payment request not found';
  end if;
  if request.status = 'paid' and request.paid_tx_hash = hash then
    return request;
  end if;
  if request.status <> 'open' then
    raise exception 'This request is no longer open';
  end if;

  update public.payment_requests
  set status = 'paid', paid_tx_hash = hash, paid_by = p_payer, paid_at = now()
  where id = request.id
  returning * into request;
  return request;
end;
$$;
revoke execute on function public.mark_payment_request_paid(text, text, uuid) from public, anon, authenticated;
grant execute on function public.mark_payment_request_paid(text, text, uuid) to service_role;

-- Same function as before, with a clear message for suspended businesses.
create or replace function public.create_payment_request(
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
  if business.status = 'suspended' then
    raise exception 'Your business is suspended. Contact KwanPay to restore payments';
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

-- Stop two people paying the same payment request.
--
-- pay-request used to check that a request was open, send the money on
-- Stellar, and only then mark it paid. Two payers (or one payer on two
-- devices) could both pass the check and both pay; only the first was
-- recorded. Now the edge function reserves the request for one payer
-- before any money moves, and cancelling is refused while a payment is in
-- progress.

alter table public.payment_requests
  add column if not exists paying_by uuid,
  add column if not exists paying_until timestamptz;

comment on column public.payment_requests.paying_by is
  'The KwanPay user currently paying this request (set by claim_payment_request).';
comment on column public.payment_requests.paying_until is
  'The reservation for paying_by lasts until this time; after it, others may pay.';

-- Reserve an open request for one payer, for p_lease_seconds. The same
-- payer may renew it (a retry after a dropped connection); anyone else is
-- refused until it lapses. Service role only: called by dfns-wallet.
create or replace function public.claim_payment_request(
  p_reference text,
  p_payer uuid,
  p_lease_seconds integer default 120
)
returns public.payment_requests
language plpgsql
security definer
set search_path to ''
as $function$
declare
  request public.payment_requests;
begin
  if p_payer is null then
    raise exception 'A payer is required';
  end if;

  select * into request from public.payment_requests
  where reference = upper(trim(p_reference))
  for update;

  if not found then
    raise exception 'Payment request not found';
  end if;
  if request.status = 'paid' then
    raise exception 'This request has already been paid';
  end if;
  if request.status <> 'open' then
    raise exception 'This request was cancelled';
  end if;
  if request.expires_at <= now() then
    raise exception 'This request has expired';
  end if;
  if request.paying_until is not null
     and request.paying_until > now()
     and request.paying_by is distinct from p_payer then
    raise exception 'Someone is already paying this request. Try again in a moment.';
  end if;

  update public.payment_requests
  set paying_by = p_payer,
      paying_until = now() + make_interval(secs => greatest(30, least(p_lease_seconds, 600)))
  where id = request.id
  returning * into request;

  return request;
end;
$function$;

-- Give back a reservation when the payment certainly did not start (for
-- example, not enough balance). Service role only.
create or replace function public.release_payment_request_claim(
  p_reference text,
  p_payer uuid
)
returns void
language plpgsql
security definer
set search_path to ''
as $function$
begin
  update public.payment_requests
  set paying_by = null, paying_until = null
  where reference = upper(trim(p_reference))
    and paying_by = p_payer
    and status = 'open';
end;
$function$;

revoke all on function public.claim_payment_request(text, uuid, integer) from public, anon, authenticated;
revoke all on function public.release_payment_request_claim(text, uuid) from public, anon, authenticated;
grant execute on function public.claim_payment_request(text, uuid, integer) to service_role;
grant execute on function public.release_payment_request_claim(text, uuid) to service_role;

-- Cancelling is refused while someone is paying, so a payment can't land
-- on a request that was cancelled mid-way.
create or replace function public.cancel_payment_request(p_request_id uuid)
returns public.payment_requests
language plpgsql
security definer
set search_path to ''
as $function$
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
  if request.paying_until is not null and request.paying_until > now() then
    raise exception 'A payment is in progress. Try again in a moment.';
  end if;

  update public.payment_requests set status = 'cancelled'
  where id = p_request_id
  returning * into request;
  return request;
end;
$function$;

-- Marking paid also clears any reservation.
create or replace function public.mark_payment_request_paid(
  p_reference text,
  p_tx_hash text,
  p_payer uuid default null,
  p_from text default null
)
returns public.payment_requests
language plpgsql
security definer
set search_path to ''
as $function$
declare
  request public.payment_requests;
  business public.businesses;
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
  set status = 'paid', paid_tx_hash = hash, paid_by = p_payer,
      paid_from = p_from, paid_at = now(),
      paying_by = null, paying_until = null
  where id = request.id
  returning * into request;

  if p_payer is not null then
    select * into business from public.businesses where id = request.business_id;
    insert into public.transactions (
      wallet_id, type, amount, currency, status, description,
      reference, provider, provider_reference
    ) values (
      p_payer, 'Payment', request.amount, 'USDC', 'Completed',
      business.display_name
        || coalesce(' · ' || request.booking_reference, '')
        || coalesce(' · ' || request.description, ''),
      request.reference, 'stellar_testnet', hash
    )
    on conflict do nothing;
  end if;

  return request;
end;
$function$;

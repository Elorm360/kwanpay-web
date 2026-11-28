-- Merchant payments: close two gaps found in the first end-to-end test.
--
-- 1. A paid request now also appears in the payer's KwanPay activity: when
--    the payer is a KwanPay user, mark_payment_request_paid writes a
--    completed USDC Payment to public.transactions in the same call, with
--    the Stellar hash as provider_reference (the receipt links to it).
-- 2. Requests can be paid from any Stellar wallet. paid_from records the
--    sending account; paid_by stays null when the sender is not a KwanPay
--    wallet.

alter table public.payment_requests
  add column paid_from text
    check (paid_from is null or paid_from ~ '^G[A-Z2-7]{55}$');

drop function public.mark_payment_request_paid(text, text, uuid);

-- Service role only (dfns-wallet, after verifying the payment on Horizon).
-- Repeating with the same hash is a no-op.
create function public.mark_payment_request_paid(
  p_reference text,
  p_tx_hash text,
  p_payer uuid default null,
  p_from text default null
)
returns public.payment_requests
language plpgsql
security definer
set search_path = ''
as $$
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
      paid_from = p_from, paid_at = now()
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
$$;
revoke execute on function public.mark_payment_request_paid(text, text, uuid, text) from public, anon, authenticated;
grant execute on function public.mark_payment_request_paid(text, text, uuid, text) to service_role;

-- Backfill: requests already paid by a KwanPay user get their activity row.
insert into public.transactions (
  wallet_id, type, amount, currency, status, description,
  reference, provider, provider_reference, created_at
)
select r.paid_by, 'Payment', r.amount, 'USDC', 'Completed',
       b.display_name
         || coalesce(' · ' || r.booking_reference, '')
         || coalesce(' · ' || r.description, ''),
       r.reference, 'stellar_testnet', r.paid_tx_hash, r.paid_at
from public.payment_requests r
join public.businesses b on b.id = r.business_id
where r.status = 'paid' and r.paid_by is not null
on conflict do nothing;

update public.payment_requests r
set paid_from = w.address
from public.user_stellar_wallets w
where r.status = 'paid' and r.paid_from is null and w.user_id = r.paid_by;

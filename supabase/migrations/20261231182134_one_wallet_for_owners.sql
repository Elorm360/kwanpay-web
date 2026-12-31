-- One wallet per person. A business used to be paid into a wallet of its own,
-- which its owner had no way to spend from. Now customers pay straight into
-- the owner's wallet, and each payment shows in the owner's activity.

alter table public.businesses drop constraint businesses_receiving_key_source_check;
alter table public.businesses add constraint businesses_receiving_key_source_check
  check (receiving_key_source in ('provided', 'kwanpay', 'owner'));
comment on column public.businesses.receiving_key_source is
  'owner: the owner''s own KwanPay wallet. provided: an account they brought. kwanpay: a separate wallet (the demo café).';
comment on column public.businesses.receiving_wallet_id is
  'A separate wallet made for this business, if there ever was one. Kept after moving to the owner''s wallet.';

-- Service role only, called by dfns-wallet. The address comes from our own
-- records, never from the caller. Safe to repeat.
create function public.use_owner_wallet(p_business_id uuid)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  business public.businesses;
  owner_address text;
begin
  select * into business from public.businesses where id = p_business_id for update;
  if not found then raise exception 'Business not found'; end if;
  if business.stellar_receiving_key is not null then return business.stellar_receiving_key; end if;
  if business.status <> 'approved' then raise exception 'Your business is not approved yet'; end if;

  select address into owner_address from public.user_stellar_wallets
  where user_id = business.owner_id and activated_at is not null;
  if owner_address is null then raise exception 'The owner has no wallet yet'; end if;

  update public.businesses
  set stellar_receiving_key = owner_address, receiving_key_source = 'owner', updated_at = now()
  where id = business.id;
  return owner_address;
end;
$$;
revoke all on function public.use_owner_wallet(uuid) from public, anon, authenticated;
grant execute on function public.use_owner_wallet(uuid) to service_role;

-- Businesses that already have a separate wallet. Codes are tied to the
-- address they were made with, so one with a code still open is left alone.
update public.businesses b
set stellar_receiving_key = w.address, receiving_key_source = 'owner', updated_at = now()
from public.user_stellar_wallets w
where w.user_id = b.owner_id and w.address is not null and w.activated_at is not null
  and b.receiving_key_source = 'kwanpay' and not b.is_demo
  and not exists (select 1 from public.payment_requests r
                  where r.business_id = b.id and r.status = 'open' and r.expires_at > now());

-- As before, and when the money landed in the owner's own wallet it is
-- written in their activity too, whoever paid.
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
  details text;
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

  select * into business from public.businesses where id = request.business_id;
  details := coalesce(' · ' || request.booking_reference, '') || coalesce(' · ' || request.description, '');

  if p_payer is not null then
    insert into public.transactions (
      wallet_id, type, amount, currency, status, description,
      reference, provider, provider_reference
    ) values (
      p_payer, 'Payment', request.amount, 'USDC', 'Completed',
      business.display_name || details,
      request.reference, 'stellar_testnet', hash
    )
    on conflict do nothing;
  end if;

  if exists (select 1 from public.user_stellar_wallets w
             where w.user_id = business.owner_id and w.address = request.destination) then
    insert into public.transactions (
      wallet_id, type, amount, currency, status, description,
      reference, provider, provider_reference
    ) values (
      business.owner_id, 'Receive', request.amount, 'USDC', 'Completed',
      'Customer payment' || details,
      request.reference || '-R', 'stellar_testnet', request.reference
    )
    on conflict do nothing;
  end if;

  return request;
end;
$function$;

-- The owner already hears about a paid code from payment_requests_notify, so
-- the line in their activity says nothing more.
create or replace function public.notify_transaction()
returns trigger language plpgsql security definer set search_path to ''
as $function$
begin
  if new.status <> 'Completed' or new.reference is null
     or new.type not in ('Payment', 'Receive')
     or (new.type = 'Receive' and new.reference like 'KWP-REQ-%') then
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

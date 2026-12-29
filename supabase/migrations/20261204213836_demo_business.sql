-- Private beta: "Try a demo payment". A demo café that any tester can pay
-- with their free test dollars, so each tester can finish a payment alone
-- without a real business making codes for them.
--
-- The café is an ordinary approved business with a real (Testnet) receiving
-- wallet, owned by a system account nobody can sign in to, and marked
-- is_demo so it stays out of the business list. Its codes are made by
-- dfns-wallet through create_demo_payment_request (service role only), one
-- open code per tester at a time.

alter table public.businesses
  add column if not exists is_demo boolean not null default false;
comment on column public.businesses.is_demo is
  'The beta demo café: paid with test dollars from "Try a demo payment". Hidden from the business list.';

alter table public.payment_requests
  add column if not exists demo_payer uuid references auth.users(id) on delete cascade;
comment on column public.payment_requests.demo_payer is
  'For demo café codes: the tester the code was made for.';
create index if not exists payment_requests_demo_payer_idx
  on public.payment_requests (demo_payer) where demo_payer is not null;

-- The demo café never appears in the Pay page's list of real businesses.
create or replace function public.list_kwanpay_businesses()
returns table (id uuid, display_name text, category text, city text, country text)
language sql
stable
security definer
set search_path to ''
as $function$
  select b.id, b.display_name, b.category, b.city, b.country
  from public.businesses b
  where b.status = 'approved'
    and b.stellar_receiving_key is not null
    and not b.is_demo
  order by b.display_name;
$function$;

-- A code from the demo café for [p_payer]: their open one if they have
-- it, otherwise a new one for [p_amount] and [p_description], valid for 30
-- minutes. Same shape as create_payment_request.
create or replace function public.create_demo_payment_request(
  p_payer uuid,
  p_amount numeric,
  p_description text
)
returns public.payment_requests
language plpgsql
security definer
set search_path to ''
as $function$
declare
  business public.businesses;
  existing public.payment_requests;
  ref text;
  memo text;
  descr text := nullif(trim(coalesce(p_description, '')), '');
  uri text;
  result public.payment_requests;
begin
  if p_payer is null then
    raise exception 'A payer is required';
  end if;
  select * into business from public.businesses
  where is_demo and status = 'approved' and stellar_receiving_key is not null
  limit 1;
  if not found then
    raise exception 'The demo café is not ready';
  end if;
  if p_amount is null or p_amount <= 0 or p_amount > 100 or p_amount <> round(p_amount, 2) then
    raise exception 'Invalid demo amount';
  end if;

  select * into existing from public.payment_requests
  where business_id = business.id and demo_payer = p_payer
    and status = 'open' and expires_at > now() + interval '2 minutes'
  order by created_at desc
  limit 1;
  if found then
    return existing;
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
    business_id, reference, amount, destination, description,
    memo_hash, sep7_uri, expires_at, demo_payer
  ) values (
    business.id, ref, p_amount, business.stellar_receiving_key, descr,
    memo, uri, now() + interval '30 minutes', p_payer
  )
  returning * into result;
  return result;
end;
$function$;

revoke all on function public.create_demo_payment_request(uuid, numeric, text) from public, anon, authenticated;
grant execute on function public.create_demo_payment_request(uuid, numeric, text) to service_role;

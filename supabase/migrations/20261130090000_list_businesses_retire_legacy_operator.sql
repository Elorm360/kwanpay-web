-- The app's Pay page lists real businesses, not a hard-coded operator.
--
-- 1. list_kwanpay_businesses(): approved businesses that can take payments,
--    with only what a traveler needs to recognise them (name, category,
--    city, country). Contact details, legal names and wallets stay private.
-- 2. The legacy "TransVista Africa" operator (tourism_merchants) never went
--    through business onboarding: no review, no wallet, any booking
--    reference accepted, and payments landed in an internal ledger account.
--    It is switched off; TransVista can join through the business portal
--    like any other business.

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
  order by b.display_name;
$function$;

revoke all on function public.list_kwanpay_businesses() from public, anon;
grant execute on function public.list_kwanpay_businesses() to authenticated, service_role;

comment on function public.list_kwanpay_businesses() is
  'Approved businesses that can take KwanPay payments, public fields only. For the app''s Pay page.';

update public.tourism_merchants
set status = 'coming_soon'
where code = 'transvista_africa';

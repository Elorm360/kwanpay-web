-- Lets the admin Overview show how many wallets are left. The tables behind
-- it stay closed to everyone.
create function public.admin_wallet_places()
returns table (used integer, total integer, people_today integer, people_per_day integer)
language sql
stable
security definer
set search_path = ''
as $$
  select public.wallets_used(), l.total, public.wallets_for_people_today(), l.people_per_day
  from public.wallet_limits l;
$$;

revoke all on function public.admin_wallet_places() from public, anon, authenticated;
grant execute on function public.admin_wallet_places() to service_role;

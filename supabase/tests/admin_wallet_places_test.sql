-- The admin Overview's wallet count: right numbers, for the server only.
-- Success message: ADMIN_WALLET_PLACES_TESTS_PASSED.
do $$
declare
  r record;
begin
  delete from public.wallet_places;
  update public.wallet_limits set total = 5, people_per_day = 2;
  insert into public.wallet_places (kind, subject, reserved_at, created_at) values
    ('sponsor', 'x', now() - interval '2 days', now() - interval '2 days'),
    ('person', 'a', now(), now()),
    ('person', 'given up', now() - interval '2 hours', null);

  select * into strict r from public.admin_wallet_places();
  if (r.used, r.total, r.people_today, r.people_per_day) is distinct from (2, 5, 2, 2) then
    raise exception 'T1 wrong numbers: %', r;
  end if;
  if has_function_privilege('authenticated', 'public.admin_wallet_places()', 'execute')
    or has_function_privilege('anon', 'public.admin_wallet_places()', 'execute')
    or not has_function_privilege('service_role', 'public.admin_wallet_places()', 'execute') then
    raise exception 'T2 access is wrong';
  end if;

  raise exception 'ADMIN_WALLET_PLACES_TESTS_PASSED';
end $$;

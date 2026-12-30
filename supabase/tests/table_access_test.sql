-- Who may change which table, and that the app's own writes still work.
-- Success message: TABLE_ACCESS_TESTS_PASSED.
do $$
declare
  me uuid := gen_random_uuid();
  other uuid := gen_random_uuid();
  extra text;
  n int;
begin
  -- T1: the complete list of tables people can change.
  select string_agg(r || ' ' || c.relname || ' ' || p, ', ' order by r, c.relname, p) into extra
  from pg_class c, unnest(array['anon', 'authenticated']) r,
    unnest(array['insert', 'update', 'delete', 'truncate', 'references', 'trigger', 'maintain']) p
  where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'p', 'v')
    and has_table_privilege(r, c.oid, p)
    and (r || ' ' || c.relname || ' ' || p) <> all (array[
      'anon bookings insert', 'anon demo_requests insert',
      'authenticated bookings insert', 'authenticated demo_requests insert',
      'authenticated payment_methods insert', 'authenticated payment_methods update', 'authenticated payment_methods delete',
      'authenticated withdrawal_methods insert', 'authenticated withdrawal_methods update', 'authenticated withdrawal_methods delete',
      'authenticated profiles insert', 'authenticated profiles update',
      'authenticated wallets insert']);
  if extra is not null then raise exception 'T1 more access than expected: %', extra; end if;

  -- T2: visitors can read listings and nothing else.
  select string_agg(c.relname, ', ') into extra from pg_class c
  where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'p', 'v')
    and has_table_privilege('anon', c.oid, 'select') and c.relname <> 'listings';
  if extra is not null then raise exception 'T2 visitors can read: %', extra; end if;

  -- T3: every table has row-level security on.
  select string_agg(relname, ', ') into extra from pg_class
  where relnamespace = 'public'::regnamespace and relkind in ('r', 'p') and not relrowsecurity;
  if extra is not null then raise exception 'T3 no row-level security: %', extra; end if;

  -- T4: new things start closed.
  create table public.t4_new_table (id bigint generated always as identity);
  create function public.t4_new_function() returns int language sql as 'select 1';
  if has_table_privilege('anon', 'public.t4_new_table', 'select')
    or has_table_privilege('authenticated', 'public.t4_new_table', 'select')
    or has_function_privilege('anon', 'public.t4_new_function()', 'execute')
    or has_function_privilege('authenticated', 'public.t4_new_function()', 'execute')
    or not has_table_privilege('service_role', 'public.t4_new_table', 'select')
    or not has_function_privilege('service_role', 'public.t4_new_function()', 'execute') then
    raise exception 'T4 new tables or functions do not start closed';
  end if;

  -- T5: what the app does as a signed-in person still works.
  insert into auth.users (id, email) values (me, 'me@example.test'), (other, 'other@example.test');
  insert into public.profiles (id, full_name) values (other, 'Other Person') on conflict (id) do nothing;
  perform set_config('request.jwt.claims', json_build_object('sub', me, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', me::text, true);
  set local role authenticated;
  insert into public.wallets (id, wallet_id, balance, status, currency) values (me, 'KWP-TESTACCESS', 0, 'Active', 'USD');
  insert into public.profiles (id, full_name) values (me, 'Me')
    on conflict (id) do update set full_name = excluded.full_name;
  update public.profiles set country = 'Ghana' where id = me;
  get diagnostics n = row_count;
  if n <> 1 then raise exception 'T5 could not update my profile'; end if;
  perform 1 from public.wallets where id = me;
  if not found then raise exception 'T5 could not read my wallet'; end if;
  perform 1 from public.transactions;
  perform 1 from public.wallet_balances;
  perform 1 from public.fx_rates;
  perform 1 from public.payment_methods;
  perform 1 from public.businesses;
  perform 1 from public.payment_requests;
  perform 1 from public.unmatched_payments;
  perform 1 from public.user_stellar_wallets;
  perform 1 from public.wallet_tags;
  perform id, title from public.notifications;
  perform 1 from public.reconcile_wallet();

  insert into public.payment_methods (user_id, kind, rail, msisdn, is_default) values (me, 'momo', 'mtn', '233240000001', true);
  update public.payment_methods set is_default = false where user_id = me;
  delete from public.payment_methods where user_id = me;
  get diagnostics n = row_count;
  if n <> 1 then raise exception 'T5 could not remove my number'; end if;

  -- T6: someone else's profile stays out of reach.
  perform 1 from public.profiles where id = other;
  if found then raise exception 'T6 read another profile'; end if;
  update public.profiles set full_name = 'Changed' where id = other;
  get diagnostics n = row_count;
  if n <> 0 then raise exception 'T6 changed another profile'; end if;
  begin
    perform 1 from public.rate_limits;
    raise exception 'T6 read a server-only table';
  exception when insufficient_privilege then null;
  end;
  reset role;

  raise exception 'TABLE_ACCESS_TESTS_PASSED';
end $$;

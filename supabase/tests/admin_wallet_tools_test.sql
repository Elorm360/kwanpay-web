-- End-to-end test of the admin wallet tools. Run after the migration; the
-- final RAISE aborts it on purpose, so nothing persists whether the tests
-- pass or fail. Success message: ADMIN_WALLET_TESTS_PASSED.
do $$
declare
  ama uuid := gen_random_uuid();
  kofi uuid := gen_random_uuid();
  boss uuid := gen_random_uuid();
  helper uuid := gen_random_uuid();
  looker uuid := gen_random_uuid();
  shop uuid;
  key_shop text := 'G' || repeat('A', 55);
  key_ama text := 'G' || repeat('C', 55);
  c integer;
  chk public.ledger_checks;
  kind text;
begin
  insert into auth.users (id, email, aud, role, instance_id)
  select u, u || '@test.invalid', 'authenticated', 'authenticated', '00000000-0000-0000-0000-000000000000'
  from unnest(array[ama, kofi, boss, helper, looker]) u;
  insert into public.wallets (id, wallet_id, balance, status, currency)
  values (ama, 'KWPHOLDTESTA', 0, 'Active', 'USD'), (kofi, 'KWPHOLDTESTB', 0, 'Active', 'USD')
  on conflict (id) do update set wallet_id = excluded.wallet_id;
  insert into public.admin_users (id, email, display_name, role) values
    (boss, 'boss@test.invalid', 'Test Boss', 'admin'),
    (helper, 'helper@test.invalid', 'Test Helper', 'operator'),
    (looker, 'looker@test.invalid', 'Test Looker', 'viewer');
  insert into public.businesses (owner_id, display_name, category, country, contact_email, status, stellar_receiving_key, receiving_key_source)
  values (kofi, 'Hold Test Shop', 'food', 'GH', 'a@test.invalid', 'approved', key_shop, 'provided') returning id into shop;
  insert into public.payment_requests (business_id, reference, amount, destination, memo_hash, sep7_uri, expires_at)
  values (shop, 'KWP-REQ-00000000000000BA', 5, key_shop, 'hold-memo-1', 'x', now() + interval '30 minutes');
  perform public.ledger_move('opening_balance', 'HOLD-TEST-A', null,
    public.ledger_system_account('opening_balances', 'GHS'), public.ledger_wallet_account(ama, 'GHS'), 100);
  perform public.ledger_move('opening_balance', 'HOLD-TEST-B', null,
    public.ledger_system_account('opening_balances', 'GHS'), public.ledger_wallet_account(kofi, 'GHS'), 100);

  -- 1. Who may do what -------------------------------------------------------
  begin
    perform public.admin_set_wallet_hold(looker, ama, true, 'Looks suspicious');
    raise exception 'T1 a viewer placed a hold';
  exception when others then
    if sqlerrm <> 'You are not allowed to do this' then raise; end if;
  end;
  begin
    perform public.admin_set_wallet_hold(helper, ama, true, '  no ');
    raise exception 'T1 a hold was placed without a reason';
  exception when others then
    if sqlerrm <> 'Give a reason of 5 to 500 characters' then raise; end if;
  end;
  perform public.admin_set_wallet_hold(helper, ama, true, 'Reported stolen phone');
  begin
    perform public.admin_set_wallet_hold(boss, ama, true, 'Second hold');
    raise exception 'T1 a second hold was placed';
  exception when others then
    if sqlerrm <> 'This wallet is already on hold' then raise; end if;
  end;
  begin
    perform public.admin_set_wallet_hold(helper, ama, false, 'Phone was found');
    raise exception 'T1 an operator released a hold';
  exception when others then
    if sqlerrm <> 'Only an admin or owner can release a hold' then raise; end if;
  end;

  -- 2. Nothing goes out of a held wallet --------------------------------------
  perform set_config('request.jwt.claims', json_build_object('sub', ama, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', ama::text, true);
  begin
    perform public.transfer_funds('KWPHOLDTESTB', 10, 'KWP-TXN-HOLDTEST1', 'GHS');
    raise exception 'T2 a held wallet sent money';
  exception when others then
    if sqlerrm not like 'Your wallet is on hold%' then raise; end if;
  end;
  foreach kind in array array['Payment', 'Withdrawal', 'Convert Out'] loop
    begin
      insert into public.transactions (wallet_id, type, amount, currency, status, description, reference)
      values (ama, kind, 1, 'GHS', 'Pending', 'x', 'KWP-TXN-HOLD-' || replace(upper(kind), ' ', '-'));
      raise exception 'T2 % got through', kind;
    exception when others then
      if sqlerrm not like 'Your wallet is on hold%' then raise; end if;
    end;
  end loop;
  begin
    perform public.claim_payment_request('KWP-REQ-00000000000000BA', ama);
    raise exception 'T2 a held wallet started a blockchain payment';
  exception when others then
    if sqlerrm not like 'Your wallet is on hold%' then raise; end if;
  end;
  if (select available from public.wallet_balances where wallet_id = ama and currency = 'GHS') <> 100 then
    raise exception 'T2 the held balance changed';
  end if;

  -- 3. Money still arrives, and what already happened is still recorded -------
  perform set_config('request.jwt.claims', json_build_object('sub', kofi, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', kofi::text, true);
  perform public.transfer_funds('KWPHOLDTESTA', 7, 'KWP-TXN-HOLDTEST2', 'GHS');
  if (select available from public.wallet_balances where wallet_id = ama and currency = 'GHS') <> 107 then
    raise exception 'T3 a held wallet could not receive';
  end if;
  perform public.mark_payment_request_paid('KWP-REQ-00000000000000BA', repeat('d', 64), ama, key_ama);
  if not exists (select 1 from public.transactions where wallet_id = ama and reference = 'KWP-REQ-00000000000000BA') then
    raise exception 'T3 a payment that already happened was not recorded';
  end if;

  -- 4. Finding a wallet --------------------------------------------------------
  select count(*) into c from public.admin_find_wallets('kwpholdtesta') f where f.id = ama and f.on_hold;
  if c <> 1 then raise exception 'T4 not found by wallet ID'; end if;
  select count(*) into c from public.admin_find_wallets(left(ama::text, 20)) f where f.id = ama;
  if c <> 1 then raise exception 'T4 not found by email'; end if;
  select count(*) into c from public.admin_find_wallets('kwp-req-00000000000000ba') f where f.id = ama;
  if c <> 1 then raise exception 'T4 not found by payment reference'; end if;
  select count(*) into c from public.admin_find_wallets('%');
  if c <> 0 then raise exception 'T4 a wildcard matched everyone'; end if;

  -- 5. Release, and the permanent record ----------------------------------------
  perform public.admin_set_wallet_hold(boss, ama, false, 'Phone was found');
  perform set_config('request.jwt.claims', json_build_object('sub', ama, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', ama::text, true);
  perform public.transfer_funds('KWPHOLDTESTB', 10, 'KWP-TXN-HOLDTEST3', 'GHS');
  if (select string_agg(action || ' by ' || admin_name || ': ' || reason, '; ' order by id)
      from public.wallet_admin_events where wallet_id = ama)
     is distinct from 'hold by Test Helper: Reported stolen phone; release by Test Boss: Phone was found' then
    raise exception 'T5 the record is wrong';
  end if;
  begin
    update public.wallet_admin_events set reason = 'changed' where wallet_id = ama;
    raise exception 'T5 the record was edited';
  exception when others then
    if sqlerrm <> 'The admin record cannot be changed' then raise; end if;
  end;
  begin
    delete from public.wallet_admin_events where wallet_id = ama;
    raise exception 'T5 the record was deleted';
  exception when others then
    if sqlerrm <> 'The admin record cannot be changed' then raise; end if;
  end;

  -- 6. Checking the books ---------------------------------------------------------
  chk := public.run_ledger_check(boss);
  if chk.problem_count <> 0 or chk.problems <> '[]'::jsonb or chk.checked_by is distinct from boss then
    raise exception 'T6 clean books reported: %', chk;
  end if;
  update public.wallet_balances set available = available + 1 where wallet_id = ama and currency = 'GHS';
  chk := public.run_ledger_check();
  if chk.problem_count <> 1 or chk.problems -> 0 ->> 'problem' <> 'wallet cache differs from ledger' then
    raise exception 'T6 a wrong balance was missed: %', chk;
  end if;

  -- 7. Nobody else can reach any of it ----------------------------------------------
  if exists (
    select 1 from unnest(array['anon', 'authenticated']) r,
      unnest(array['public.wallet_holds', 'public.wallet_admin_events', 'public.ledger_checks']) t
    where has_table_privilege(r, t, 'select') or has_table_privilege(r, t, 'insert')
  ) or exists (
    select 1 from unnest(array['anon', 'authenticated']) r,
      unnest(array['public.admin_find_wallets(text)', 'public.run_ledger_check(uuid)', 'public.wallet_is_held(uuid)',
        'public.admin_set_wallet_hold(uuid,uuid,boolean,text)', 'public.claim_payment_request(text,uuid,integer)']) f
    where has_function_privilege(r, f, 'execute')
  ) or has_table_privilege('service_role', 'public.wallet_admin_events', 'insert') then
    raise exception 'T7 someone has access they should not have';
  end if;

  raise exception 'ADMIN_WALLET_TESTS_PASSED';
end;
$$;

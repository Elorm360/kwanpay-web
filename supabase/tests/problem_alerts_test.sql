-- End-to-end test of problem alerts. Run after the migration; the final
-- RAISE aborts it on purpose, so nothing persists whether the tests pass or
-- fail. Success message: PROBLEM_ALERTS_TESTS_PASSED.
do $$
declare
  me uuid := gen_random_uuid();
  other uuid := gen_random_uuid();
  boss uuid := gen_random_uuid();
  helper uuid := gen_random_uuid();
  shop uuid;
  key_shop text := 'G' || repeat('A', 55);
  c integer;
  good jsonb := '[{"name":"wallet_service","ok":true,"detail":""},{"name":"payment_network","ok":true,"detail":""},{"name":"sponsor_balance","ok":true,"detail":"9000 left."}]';
  bad jsonb := '[{"name":"wallet_service","ok":false,"detail":"It answered with error 402."}]';
begin
  -- Start from a clean slate, whatever is live. All undone at the end.
  delete from public.system_alerts;
  delete from public.system_monitors;
  delete from public.alert_recipients;
  delete from public.notifications;
  perform public.run_ledger_check();

  insert into auth.users (id, email, aud, role, instance_id)
  select u, u || '@test.invalid', 'authenticated', 'authenticated', '00000000-0000-0000-0000-000000000000'
  from unnest(array[me, other, boss, helper]) u;
  insert into public.wallets (id, wallet_id, balance, status, currency)
  values (me, 'KWPALERTTESTA', 0, 'Active', 'USD'), (other, 'KWPALERTTESTB', 0, 'Active', 'USD')
  on conflict (id) do update set wallet_id = excluded.wallet_id;
  insert into public.admin_users (id, email, display_name, role) values
    (boss, 'boss@test.invalid', 'Test Boss', 'admin'), (helper, 'helper@test.invalid', 'Test Helper', 'operator');

  -- 1. Who gets alerts --------------------------------------------------------
  begin
    perform public.admin_set_alert_recipient(helper, me || '@test.invalid', true);
    raise exception 'T1 an operator changed who gets alerts';
  exception when others then
    if sqlerrm <> 'Only an admin or owner can do this' then raise; end if;
  end;
  begin
    perform public.admin_set_alert_recipient(boss, 'nobody@test.invalid', true);
    raise exception 'T1 a stranger was added';
  exception when others then
    if sqlerrm <> 'No KwanPay app account uses that email' then raise; end if;
  end;
  perform public.admin_set_alert_recipient(boss, upper(me || '@test.invalid'), true);
  begin
    perform public.admin_send_test_alert(boss);
    raise exception 'T1 a test alert went to nobody';
  exception when others then
    if sqlerrm <> 'Nobody on the list has a phone with notifications on' then raise; end if;
  end;
  insert into public.device_tokens (token, user_id, platform, created_at)
  values ('alert-test-token-aaaaaaaaaaaa', me, 'android', now() - interval '2 days');
  perform public.admin_send_test_alert(boss);
  if not exists (select 1 from public.notifications where user_id = me and kind = 'system_alert' and title = 'Test alert') then
    raise exception 'T1 no test alert';
  end if;
  update public.notifications set pushed_at = now();

  -- 2. All well: silence -------------------------------------------------------
  perform public.record_monitor_results(good);
  select count(*) into c from public.system_alerts;
  if c <> 0 then raise exception 'T2 alerts with nothing wrong: %', (select jsonb_agg(kind) from public.system_alerts); end if;

  -- 3. The wallet service: a blip is quiet, two in a row alert once ------------
  perform public.record_monitor_results(bad);
  if exists (select 1 from public.system_alerts) then raise exception 'T3 one failure alerted'; end if;
  perform public.record_monitor_results(bad);
  perform public.record_monitor_results(bad);
  select count(*) into c from public.notifications where user_id = me and title = 'The wallet service has stopped working';
  if c <> 1 then raise exception 'T3 expected one alert, got %', c; end if;
  if exists (select 1 from public.notifications where user_id = other) then raise exception 'T3 someone else was told'; end if;
  if (select body from public.system_alerts where kind = 'wallet_service') not like '%error 402.' then
    raise exception 'T3 the alert lost its detail';
  end if;
  perform public.record_monitor_results(good);
  if not exists (select 1 from public.system_alerts where kind = 'wallet_service' and resolved_at is not null)
    or not exists (select 1 from public.notifications where user_id = me and title = 'Cleared: The wallet service has stopped working') then
    raise exception 'T3 recovery was not told';
  end if;
  -- And it can happen again.
  perform public.record_monitor_results(bad);
  perform public.record_monitor_results(bad);
  select count(*) into c from public.notifications where user_id = me and title = 'The wallet service has stopped working';
  if c <> 2 then raise exception 'T3 the second outage was not told'; end if;

  -- 4. Low funds alert at once; a stopped monitor alerts -------------------------
  perform public.record_monitor_results('[{"name":"sponsor_balance","ok":false,"detail":"12 left."}]');
  if not exists (select 1 from public.system_alerts where kind = 'sponsor_balance' and resolved_at is null) then
    raise exception 'T4 low funds were not told';
  end if;
  perform public.record_monitor_results(good);
  update public.system_monitors set checked_at = now() - interval '31 minutes';
  perform public.check_system();
  if not exists (select 1 from public.system_alerts where kind = 'monitor_stopped' and resolved_at is null) then
    raise exception 'T4 a stopped monitor was not told';
  end if;
  perform public.record_monitor_results(good);
  if exists (select 1 from public.system_alerts where resolved_at is null) then raise exception 'T4 not cleared'; end if;

  -- 5. A payment that didn't finish -----------------------------------------------
  insert into public.businesses (owner_id, display_name, category, country, contact_email, status, stellar_receiving_key, receiving_key_source)
  values (other, 'Alert Test Shop', 'food', 'GH', 'a@test.invalid', 'approved', key_shop, 'provided') returning id into shop;
  insert into public.payment_requests (business_id, reference, amount, destination, memo_hash, sep7_uri, expires_at)
  values (shop, 'KWP-REQ-00000000000000CA', 5, key_shop, 'alert-memo-1', 'x', now() + interval '30 minutes');
  perform public.claim_payment_request('KWP-REQ-00000000000000CA', me);
  perform public.check_system();
  if exists (select 1 from public.system_alerts where kind = 'payment_stuck') then raise exception 'T5 alerted while paying'; end if;
  update public.payment_requests set paying_until = now() - interval '11 minutes' where reference = 'KWP-REQ-00000000000000CA';
  perform public.check_system();
  if (select body from public.system_alerts where kind = 'payment_stuck' and resolved_at is null)
     not like 'USDC 5.00, KWP-REQ-00000000000000CA%' then
    raise exception 'T5 an unfinished payment was not told';
  end if;
  perform public.mark_payment_request_paid('KWP-REQ-00000000000000CA', repeat('e', 64), me, 'G' || repeat('C', 55));
  update public.notifications set pushed_at = now();
  perform public.check_system();
  if exists (select 1 from public.system_alerts where resolved_at is null) then raise exception 'T5 not cleared once paid'; end if;

  -- 6. Money waiting, phones unreached, and the books ------------------------------
  insert into public.transactions (wallet_id, type, amount, currency, status, description, reference, created_at)
  values (me, 'Withdrawal', 3, 'GHS', 'Pending', 'x', 'KWP-TXN-ALERTTEST1', now() - interval '25 hours');
  insert into public.notifications (user_id, kind, title, body, reference, created_at)
  values (me, 'payment_sent', 'x', 'x', 'unsent', now() - interval '20 minutes');
  update public.ledger_checks set checked_at = checked_at - interval '37 hours';
  perform public.check_system();
  select count(distinct kind) into c from public.system_alerts
  where resolved_at is null and kind in ('transfer_waiting', 'phones_unreached', 'books_unchecked');
  if c <> 3 then raise exception 'T6 expected 3 problems, got %', c; end if;
  insert into public.wallet_balances (wallet_id, currency, available) values (me, 'GHS', 1)
  on conflict (wallet_id, currency) do update set available = 1;
  perform public.run_ledger_check();
  perform public.check_system();
  if not exists (select 1 from public.system_alerts where kind = 'books_disagree' and resolved_at is null)
    or exists (select 1 from public.system_alerts where kind = 'books_unchecked' and resolved_at is null) then
    raise exception 'T6 the books alert is wrong';
  end if;

  -- 7. Nobody else can reach any of it -----------------------------------------------
  if exists (
    select 1 from unnest(array['anon', 'authenticated']) r,
      unnest(array['public.system_monitors', 'public.system_alerts', 'public.alert_recipients']) t
    where has_table_privilege(r, t, 'select') or has_table_privilege(r, t, 'insert')
  ) or exists (
    select 1 from unnest(array['anon', 'authenticated']) r,
      unnest(array['public.check_system()', 'public.record_monitor_results(jsonb)', 'public.open_alert(text,text,text,text)',
        'public.call_background_function(text)', 'public.call_payment_worker()', 'public.admin_list_alert_recipients()',
        'public.admin_set_alert_recipient(uuid,text,boolean)', 'public.admin_send_test_alert(uuid)']) f
    where has_function_privilege(r, f, 'execute')
  ) then
    raise exception 'T7 someone has access they should not have';
  end if;

  raise exception 'PROBLEM_ALERTS_TESTS_PASSED';
end;
$$;

-- End-to-end test of payment notifications. Run after the migration; the
-- final RAISE aborts it on purpose, so nothing persists whether the tests
-- pass or fail. Success message: NOTIFICATION_TESTS_PASSED.
do $$
declare
  payer uuid := gen_random_uuid();
  owner uuid := gen_random_uuid();
  demo_owner uuid := gen_random_uuid();
  shop uuid;
  demo uuid;
  req uuid;
  key_shop text := 'G' || repeat('A', 55);
  key_demo text := 'G' || repeat('B', 55);
  key_payer text := 'G' || repeat('C', 55);
  n public.notifications;
  c integer;
begin
  insert into auth.users (id, email, aud, role, instance_id)
  select u, u || '@test.invalid', 'authenticated', 'authenticated', '00000000-0000-0000-0000-000000000000'
  from unnest(array[payer, owner, demo_owner]) u;
  insert into public.wallets (id, wallet_id, balance, status, currency)
  values (payer, 'KWPNOTIFYA', 0, 'Active', 'USD'), (owner, 'KWPNOTIFYB', 0, 'Active', 'USD')
  on conflict (id) do update set wallet_id = excluded.wallet_id;
  insert into public.businesses (owner_id, display_name, category, country, contact_email, status, stellar_receiving_key, receiving_key_source)
  values (owner, 'Notify Test Shop', 'food', 'GH', 'a@test.invalid', 'approved', key_shop, 'provided') returning id into shop;
  update public.businesses set is_demo = false where is_demo;
  insert into public.businesses (owner_id, display_name, category, country, contact_email, status, stellar_receiving_key, receiving_key_source, is_demo)
  values (demo_owner, 'Notify Demo', 'food', 'GH', 'b@test.invalid', 'approved', key_demo, 'provided', true) returning id into demo;

  -- 1. Phones: a phone follows whoever signed in last ------------------------
  perform set_config('request.jwt.claims', json_build_object('sub', payer, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', payer::text, true);
  perform public.register_device_token('test-token-aaaaaaaaaaaaaaaaaaaa', 'android');
  perform set_config('request.jwt.claims', json_build_object('sub', owner, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', owner::text, true);
  perform public.register_device_token('test-token-aaaaaaaaaaaaaaaaaaaa', 'android');
  if (select user_id from public.device_tokens where token = 'test-token-aaaaaaaaaaaaaaaaaaaa') <> owner then
    raise exception 'T1 the phone stayed with the earlier account';
  end if;

  -- 2. A paid request tells both sides, once ---------------------------------
  insert into public.payment_requests (business_id, reference, amount, destination, description, booking_reference, memo_hash, sep7_uri, expires_at)
  values (shop, 'KWP-REQ-00000000000000AA', 12.5, key_shop, 'Lunch for two', 'BOOK-1', 'test-memo-1', 'x', now() + interval '30 minutes');
  perform public.mark_payment_request_paid('KWP-REQ-00000000000000AA', repeat('a', 64), payer, key_payer);
  perform public.mark_payment_request_paid('KWP-REQ-00000000000000AA', repeat('a', 64), payer, key_payer);
  select * into n from public.notifications where user_id = owner;
  if n.title is distinct from 'You received USDC 12.50' or n.body is distinct from 'BOOK-1 · Lunch for two' then
    raise exception 'T2 owner: % / %', n.title, n.body;
  end if;
  select * into n from public.notifications where user_id = payer;
  if n.title is distinct from 'Payment made' or n.body is distinct from 'You paid USDC 12.50 to Notify Test Shop.' then
    raise exception 'T2 payer: % / %', n.title, n.body;
  end if;
  select count(*) into c from public.notifications where user_id in (payer, owner);
  if c <> 2 then raise exception 'T2 expected 2 notifications, got %', c; end if;

  -- 3. Paid from an unknown wallet: only the business hears --------------------
  insert into public.payment_requests (business_id, reference, amount, destination, memo_hash, sep7_uri, expires_at)
  values (shop, 'KWP-REQ-00000000000000AB', 3, key_shop, 'test-memo-2', 'x', now() + interval '30 minutes');
  perform public.mark_payment_request_paid('KWP-REQ-00000000000000AB', repeat('b', 64), null, key_payer);
  if (select body from public.notifications where user_id = owner and reference = 'KWP-REQ-00000000000000AB')
     is distinct from 'Your payment request was paid.' then
    raise exception 'T3 wrong or missing notification';
  end if;

  -- 4. The demo café's system account is never notified; the payer is ---------
  insert into public.payment_requests (business_id, reference, amount, destination, memo_hash, sep7_uri, expires_at)
  values (demo, 'KWP-REQ-00000000000000AC', 1.5, key_demo, 'test-memo-3', 'x', now() + interval '30 minutes');
  perform public.mark_payment_request_paid('KWP-REQ-00000000000000AC', repeat('c', 64), payer, key_payer);
  if exists (select 1 from public.notifications where user_id = demo_owner) then
    raise exception 'T4 the demo account was notified';
  end if;
  if not exists (select 1 from public.notifications where user_id = payer and reference = 'KWP-REQ-00000000000000AC') then
    raise exception 'T4 the demo payer was not notified';
  end if;

  -- 5. Pending says nothing; completing says it once; incoming money too ------
  insert into public.transactions (wallet_id, type, amount, currency, status, description, reference, provider)
  values (payer, 'Payment', 2, 'USDC', 'Pending', 'Somewhere', 'KWP-TXN-NOTIFY-1', 'stellar_testnet');
  if exists (select 1 from public.notifications where reference = 'KWP-TXN-NOTIFY-1') then
    raise exception 'T5 notified while pending';
  end if;
  update public.transactions set status = 'Completed' where reference = 'KWP-TXN-NOTIFY-1';
  if (select count(*) from public.notifications where reference = 'KWP-TXN-NOTIFY-1') <> 1 then
    raise exception 'T5 completion not notified once';
  end if;
  insert into public.transactions (wallet_id, type, amount, currency, status, description, reference, provider)
  values (owner, 'Receive', 1200, 'GHS', 'Completed', 'Transfer Received', 'KWP-TXN-NOTIFY-2-R', 'kwanpay_transfer');
  if (select title from public.notifications where reference = 'KWP-TXN-NOTIFY-2-R') is distinct from 'You received GH₵ 1,200.00' then
    raise exception 'T5 transfer: wrong title';
  end if;

  -- 6. Money for an expired code -----------------------------------------------
  insert into public.payment_requests (business_id, reference, amount, destination, memo_hash, sep7_uri, expires_at)
  values (shop, 'KWP-REQ-00000000000000AD', 4, key_shop, 'test-memo-4', 'x', now() - interval '5 minutes') returning id into req;
  insert into public.unmatched_payments (request_id, business_id, tx_hash, from_address, amount, reason, received_at)
  values (req, shop, repeat('d', 64), key_payer, 4, 'expired', now());
  if (select body from public.notifications where user_id = owner and kind = 'payment_unmatched')
     is distinct from 'USDC 4.00 arrived for a code that had expired. Check it in your business portal.' then
    raise exception 'T6 unmatched: wrong or missing';
  end if;

  -- 7. Background check picks open and just-ended codes, not paid or twice -----
  select count(*) into c from public.claim_requests_to_check(100) where business_id in (shop, demo);
  if c <> 1 then raise exception 'T7 expected the one expired code, got %', c; end if;
  select count(*) into c from public.claim_requests_to_check(100) where business_id in (shop, demo);
  if c <> 0 then raise exception 'T7 checked again straight away'; end if;

  -- 8. Sending: only people with a phone, never twice at once ------------------
  select count(*) into c from public.claim_unsent_notifications(100) where user_id = owner;
  if c <> 4 then raise exception 'T8 expected 4 for the owner, got %', c; end if;
  if exists (select 1 from public.claim_unsent_notifications(100) where user_id in (owner, payer)) then
    raise exception 'T8 claimed twice, or for someone with no phone';
  end if;

  -- 9. Reading: your own only, no writing, and marking read is yours only ------
  perform set_config('role', 'authenticated', true);
  if exists (select 1 from public.notifications where user_id <> owner) then
    raise exception 'T9 can see other people''s notifications';
  end if;
  perform public.mark_notifications_read();
  begin
    execute 'delete from public.notifications';
    raise exception 'T9 the app could delete notifications';
  exception when insufficient_privilege then null;
  end;
  begin
    perform 1 from public.device_tokens;
    raise exception 'T9 the app can read phone tokens';
  exception when insufficient_privilege then null;
  end;
  perform set_config('role', 'postgres', true);
  if exists (select 1 from public.notifications where user_id = owner and read_at is null)
     or exists (select 1 from public.notifications where user_id = payer and read_at is not null) then
    raise exception 'T9 marking read touched the wrong rows';
  end if;

  -- 10. The worker's password is needed ------------------------------------------
  if public.check_worker_secret('wrong') or public.check_worker_secret(null) then
    raise exception 'T10 wrong password accepted';
  end if;
  if not public.check_worker_secret((select decrypted_secret from vault.decrypted_secrets where name = 'payment_worker_secret')) then
    raise exception 'T10 right password refused';
  end if;

  raise exception 'NOTIFICATION_TESTS_PASSED';
end;
$$;

-- Businesses are paid into their owner's wallet.
-- Success message: BUSINESS_WALLET_TESTS_PASSED.
do $$
declare
  owner uuid := gen_random_uuid();
  payer uuid := gen_random_uuid();
  other uuid := gen_random_uuid();
  key_owner text := 'G' || repeat('A', 55);
  key_other text := 'G' || repeat('B', 55);
  shop uuid;
  own uuid;
  r public.payment_requests;
  refused boolean := false;
begin
  insert into auth.users (id, email, aud, role, instance_id)
  select u, u || '@test.invalid', 'authenticated', 'authenticated', '00000000-0000-0000-0000-000000000000'
  from unnest(array[owner, payer, other]) u;
  insert into public.wallets (id, wallet_id, balance, status, currency)
  values (owner, 'KWPBIZA', 0, 'Active', 'USD'), (payer, 'KWPBIZB', 0, 'Active', 'USD'), (other, 'KWPBIZC', 0, 'Active', 'USD')
  on conflict (id) do update set wallet_id = excluded.wallet_id;
  insert into public.businesses (owner_id, display_name, category, country, contact_email)
  values (owner, 'Wallet Test Shop', 'food', 'GH', 'a@test.invalid') returning id into shop;

  -- T1: not before approval, and not before the owner's wallet is open.
  begin perform public.use_owner_wallet(shop); exception when others then refused := sqlerrm like '%not approved%'; end;
  if not refused then raise exception 'T1 allowed before approval'; end if;
  update public.businesses set status = 'approved' where id = shop;
  insert into public.user_stellar_wallets (user_id, provider, provider_wallet_id, network, address)
  values (owner, 'dfns', 'wa-test-owner', 'StellarTestnet', key_owner);
  refused := false;
  begin perform public.use_owner_wallet(shop); exception when others then refused := sqlerrm like '%no wallet yet%'; end;
  if not refused then raise exception 'T1 allowed before the wallet opened'; end if;

  -- T2: then it is the owner's own address, and asking again changes nothing.
  update public.user_stellar_wallets set activated_at = now() where user_id = owner;
  if public.use_owner_wallet(shop) <> key_owner or public.use_owner_wallet(shop) <> key_owner then
    raise exception 'T2 wrong address';
  end if;
  if (select receiving_key_source from public.businesses where id = shop) <> 'owner' then raise exception 'T2 source'; end if;

  -- T3: a paid code is in both people's activity, once each, and each hears once.
  perform set_config('request.jwt.claims', json_build_object('sub', owner, 'role', 'authenticated')::text, true);
  r := public.create_payment_request(12.5, 'Airport pickup', 'BK1');
  if r.destination <> key_owner then raise exception 'T3 the code pays someone else'; end if;
  perform public.mark_payment_request_paid(r.reference, repeat('a', 64), payer, key_other);
  perform public.mark_payment_request_paid(r.reference, repeat('a', 64), payer, key_other);
  if (select string_agg(type || '|' || amount || '|' || description, ',') from public.transactions where wallet_id = owner)
     is distinct from 'Receive|12.50|Customer payment · BK1 · Airport pickup' then
    raise exception 'T3 owner activity: %', (select string_agg(type || '|' || amount || '|' || description, ',') from public.transactions where wallet_id = owner);
  end if;
  if (select count(*) from public.transactions where wallet_id = payer and type = 'Payment') <> 1 then raise exception 'T3 payer activity'; end if;
  if (select string_agg(kind, ',') from public.notifications where user_id = owner) is distinct from 'payment_received' then
    raise exception 'T3 owner told: %', (select string_agg(kind, ',') from public.notifications where user_id = owner);
  end if;

  -- T4: paid from outside KwanPay, the owner still sees it.
  r := public.create_payment_request(3);
  perform public.mark_payment_request_paid(r.reference, repeat('b', 64), null, key_other);
  if (select description from public.transactions where wallet_id = owner and reference = r.reference || '-R')
     is distinct from 'Customer payment' then raise exception 'T4 missing'; end if;

  -- T5: money that went to an account they brought is not in this wallet.
  insert into public.businesses (owner_id, display_name, category, country, contact_email, status, stellar_receiving_key, receiving_key_source)
  values (other, 'Own Account Shop', 'food', 'GH', 'b@test.invalid', 'approved', key_other, 'provided') returning id into own;
  if public.use_owner_wallet(own) <> key_other then raise exception 'T5 replaced their account'; end if;
  perform set_config('request.jwt.claims', json_build_object('sub', other, 'role', 'authenticated')::text, true);
  r := public.create_payment_request(4);
  perform public.mark_payment_request_paid(r.reference, repeat('c', 64), payer, key_owner);
  if exists (select 1 from public.transactions where wallet_id = other) then raise exception 'T5 counted elsewhere''s money'; end if;

  -- T6: only the server can do this.
  if has_function_privilege('authenticated', 'public.use_owner_wallet(uuid)', 'execute')
    or has_function_privilege('anon', 'public.use_owner_wallet(uuid)', 'execute')
    or has_function_privilege('authenticated', 'public.mark_payment_request_paid(text, text, uuid, text)', 'execute')
    or has_function_privilege('authenticated', 'public.notify_transaction()', 'execute')
    or not has_function_privilege('service_role', 'public.use_owner_wallet(uuid)', 'execute') then
    raise exception 'T6 access is wrong';
  end if;

  raise exception 'BUSINESS_WALLET_TESTS_PASSED';
end $$;

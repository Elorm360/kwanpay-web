-- A trip's link, deposit, balance and cancelling.
-- Success message: TRIPS_TESTS_PASSED.
do $$
declare
  owner uuid := gen_random_uuid();
  guest uuid := gen_random_uuid();
  friend uuid := gen_random_uuid();
  acct text := 'G' || repeat('A', 55);
  acct2 text := 'G' || repeat('B', 55);
  items jsonb := '[{"kind":"tour","title":" Cape Coast Castle ","amount":60},{"kind":"driver","title":"Driver for the day","amount":40.5}]';
  t jsonb;
  c text;
  ref text;
  again text;
  bad record;
  refused text;
  n int;
begin
  insert into auth.users (id, email, aud, role, instance_id)
  select u, u || '@test.invalid', 'authenticated', 'authenticated', '00000000-0000-0000-0000-000000000000'
  from unnest(array[owner, guest, friend]) u;
  insert into public.wallets (id, wallet_id, balance, status, currency)
  values (owner, 'KWPTRIPA', 0, 'Active', 'USD'), (guest, 'KWPTRIPB', 0, 'Active', 'USD'), (friend, 'KWPTRIPC', 0, 'Active', 'USD')
  on conflict (id) do update set wallet_id = excluded.wallet_id;
  insert into public.businesses (owner_id, display_name, category, country, contact_email)
  values (owner, 'Coast Tours', 'tours', 'GH', 'a@test.invalid');

  -- T1: only an approved business that can be paid.
  perform set_config('request.jwt.claims', json_build_object('sub', guest, 'role', 'authenticated')::text, true);
  begin perform public.create_trip('A trip', items); refused := null; exception when others then refused := sqlerrm; end;
  if refused is distinct from 'Register your business first' then raise exception 'T1 no business: %', refused; end if;
  perform set_config('request.jwt.claims', json_build_object('sub', owner, 'role', 'authenticated')::text, true);
  begin perform public.create_trip('A trip', items); refused := null; exception when others then refused := sqlerrm; end;
  if refused is distinct from 'Your business is not approved yet' then raise exception 'T1 pending: %', refused; end if;
  update public.businesses set status = 'approved', stellar_receiving_key = acct, receiving_key_source = 'owner' where owner_id = owner;

  -- T2: what doesn't make sense is refused.
  for bad in select * from (values
    ('X', items, 0::numeric, null::date), ('A trip', '[]'::jsonb, 0, null), ('A trip', null, 0, null),
    ('A trip', '{"a":1}', 0, null), ('A trip', '[{"kind":"tour","title":"","amount":5}]', 0, null),
    ('A trip', '[{"kind":"boat","title":"B","amount":5}]', 0, null), ('A trip', '[{"kind":"tour","title":"B","amount":"5"}]', 0, null),
    ('A trip', '[{"kind":"tour","title":"B"}]', 0, null), ('A trip', '[{"kind":"tour","title":"B","amount":0}]', 0, null),
    ('A trip', '[{"kind":"tour","title":"B","amount":1.005}]', 0, null), ('A trip', '[{"kind":"tour","title":"B","amount":-1}]', 0, null),
    ('A trip', '[{"kind":"tour","title":"B","amount":60000},{"kind":"tour","title":"C","amount":60000}]', 0, null),
    ('A trip', items, 100.5, null), ('A trip', items, -1, null), ('A trip', items, 1.005, null),
    ('A trip', items, 0, current_date - 3)) v (title, items, deposit, starts_on)
  loop
    begin
      perform public.create_trip(bad.title, bad.items, bad.deposit, bad.starts_on);
      refused := null;
    exception when raise_exception then refused := sqlerrm; end;
    if refused is null then raise exception 'T2 allowed: %', bad; end if;
  end loop;

  -- T3: the total is added up here, not taken from the phone.
  t := public.create_trip(' Cape Coast day ', items, 30, current_date + 5, 'The Mensahs', 'Bring water');
  c := t ->> 'code';
  if c !~ '^[A-HJ-NP-Z2-9]{10}$' or (t ->> 'total')::numeric <> 100.5 or t ->> 'title' <> 'Cape Coast day'
     or t #>> '{items,0,title}' <> 'Cape Coast Castle' or t ->> 'due_part' <> 'deposit'
     or (t ->> 'due_amount')::numeric <> 30 or not (t ->> 'mine')::boolean or t ->> 'customer' <> 'The Mensahs' then
    raise exception 'T3 wrong trip: %', t;
  end if;

  -- T4: the link shows the trip, but not who it is for or how to reach anyone.
  t := public.public_trip(lower(c));
  if t ->> 'title' <> 'Cape Coast day' or t ->> 'customer' is not null or (t ->> 'mine')::boolean
     or t::text like '%test.invalid%' or t::text like '%' || acct || '%' then raise exception 'T4 shows too much: %', t; end if;
  if public.public_trip('AAAAAAAAAA') is not null then raise exception 'T4 made one up'; end if;

  -- T5: the owner can't pay it; opening it doesn't make them a guest.
  perform public.open_trip(c);
  if exists (select 1 from public.trip_guests where user_id = owner) then raise exception 'T5 the owner is a guest'; end if;
  begin perform public.trip_payment_code(c); refused := null; exception when others then refused := sqlerrm; end;
  if refused is distinct from 'This is your own trip' then raise exception 'T5 paid themselves: %', refused; end if;

  -- T6: a guest opens it once or twice, and it is in their list once.
  perform set_config('request.jwt.claims', json_build_object('sub', guest, 'role', 'authenticated')::text, true);
  if (select count(*) from public.my_trips()) <> 0 then raise exception 'T6 listed before opening'; end if;
  if public.open_trip('ZZZZZZZZZZ') is not null then raise exception 'T6 made one up'; end if;
  t := public.open_trip(' ' || lower(c) || ' ');
  perform public.open_trip(c);
  if t ->> 'customer' is not null or (select count(*) from public.my_trips()) <> 1 then raise exception 'T6 guest: %', t; end if;
  begin perform public.cancel_trip(c); refused := null; exception when others then refused := sqlerrm; end;
  if refused is null then raise exception 'T6 a guest cancelled it'; end if;

  -- T7: the same part is always the same code, even after it runs out.
  ref := public.trip_payment_code(c);
  update public.payment_requests set expires_at = now() - interval '1 hour' where reference = ref;
  again := public.trip_payment_code(c);
  if again <> ref or (select expires_at < now() from public.payment_requests where reference = ref) then raise exception 'T7 not renewed'; end if;
  if (select amount || '|' || description || '|' || destination from public.payment_requests where reference = ref)
     <> '30.00|Deposit · Cape Coast day|' || acct then raise exception 'T7 wrong code'; end if;

  -- T8: while one person is paying, another can't, and it can't be cancelled.
  perform public.claim_payment_request(ref, guest);
  perform set_config('request.jwt.claims', json_build_object('sub', friend, 'role', 'authenticated')::text, true);
  begin perform public.trip_payment_code(c); refused := null; exception when others then refused := sqlerrm; end;
  if refused not like 'Someone is already paying%' or refused is null then raise exception 'T8 two payers: %', refused; end if;
  perform set_config('request.jwt.claims', json_build_object('sub', owner, 'role', 'authenticated')::text, true);
  begin perform public.cancel_trip(c); refused := null; exception when others then refused := sqlerrm; end;
  if refused not like 'A payment is in progress%' or refused is null then raise exception 'T8 cancelled mid-payment: %', refused; end if;

  -- T9: deposit paid, then the balance, by someone else if they like.
  perform public.mark_payment_request_paid(ref, repeat('a', 64), guest, acct2);
  t := public.public_trip(c);
  if t ->> 'due_part' <> 'balance' or (t ->> 'due_amount')::numeric <> 70.5 or jsonb_array_length(t -> 'payments') <> 1 then
    raise exception 'T9 after the deposit: %', t;
  end if;
  perform set_config('request.jwt.claims', json_build_object('sub', friend, 'role', 'authenticated')::text, true);
  again := public.trip_payment_code(c);
  if again = ref then raise exception 'T9 same code'; end if;
  perform public.mark_payment_request_paid(again, repeat('b', 64), friend, acct2);
  t := public.public_trip(c);
  if t ->> 'due_part' is not null or jsonb_array_length(t -> 'payments') <> 2 then raise exception 'T9 after the balance: %', t; end if;
  begin perform public.trip_payment_code(c); refused := null; exception when others then refused := sqlerrm; end;
  if refused is distinct from 'This trip is already paid' then raise exception 'T9 paid again: %', refused; end if;
  if (select body from public.notifications where user_id = owner and reference = ref) is distinct from 'Deposit · Cape Coast day' then
    raise exception 'T9 the business was not told';
  end if;

  -- T10: no deposit means one payment. If the business moves its account, the
  -- old code stops and the new one pays the new account.
  perform set_config('request.jwt.claims', json_build_object('sub', owner, 'role', 'authenticated')::text, true);
  c := public.create_trip('Dinner', '[{"kind":"meals","title":"Dinner","amount":20}]') ->> 'code';
  perform set_config('request.jwt.claims', json_build_object('sub', guest, 'role', 'authenticated')::text, true);
  perform public.open_trip(c);
  ref := public.trip_payment_code(c);
  update public.businesses set stellar_receiving_key = acct2 where owner_id = owner;
  again := public.trip_payment_code(c);
  if again = ref or (select status from public.payment_requests where reference = ref) <> 'cancelled'
     or (select destination || amount || trip_part from public.payment_requests where reference = again) <> acct2 || '20.00full' then
    raise exception 'T10 wrong account';
  end if;

  -- T11: cancelling stops the code and tells the guest, once.
  perform set_config('request.jwt.claims', json_build_object('sub', owner, 'role', 'authenticated')::text, true);
  t := public.cancel_trip(c);
  perform public.cancel_trip(c);
  if not (t ->> 'cancelled')::boolean or t ->> 'due_part' is not null
     or (select status from public.payment_requests where reference = again) <> 'cancelled' then raise exception 'T11 still open: %', t; end if;
  select count(*) into n from public.notifications where user_id = guest and kind = 'trip_cancelled' and body = 'Coast Tours cancelled Dinner.';
  if n <> 1 then raise exception 'T11 told % times', n; end if;
  perform set_config('request.jwt.claims', json_build_object('sub', guest, 'role', 'authenticated')::text, true);
  begin perform public.trip_payment_code(c); refused := null; exception when others then refused := sqlerrm; end;
  if refused is distinct from 'This trip was cancelled' then raise exception 'T11 paid a cancelled trip: %', refused; end if;

  -- T12: a suspended business takes nothing.
  perform set_config('request.jwt.claims', json_build_object('sub', owner, 'role', 'authenticated')::text, true);
  c := public.create_trip('Lunch', '[{"kind":"meals","title":"Lunch","amount":9}]') ->> 'code';
  update public.businesses set status = 'suspended' where owner_id = owner;
  perform set_config('request.jwt.claims', json_build_object('sub', guest, 'role', 'authenticated')::text, true);
  begin perform public.trip_payment_code(c); refused := null; exception when others then refused := sqlerrm; end;
  if refused is null or (public.public_trip(c) ->> 'business_active')::boolean then raise exception 'T12 paid a suspended business'; end if;

  -- T13: guessing links is slowed down.
  update public.rate_limits set count = 120 where key = 'open-trip:' || guest;
  begin perform public.open_trip(c); refused := null; exception when others then refused := sqlerrm; end;
  if refused is null then raise exception 'T13 no limit'; end if;

  -- T14: nobody reads the tables or the server's functions directly.
  if has_table_privilege('authenticated', 'public.trips', 'select') or has_table_privilege('authenticated', 'public.trip_guests', 'select')
    or has_function_privilege('authenticated', 'public.public_trip(text)', 'execute')
    or has_function_privilege('authenticated', 'public.trip_view(public.trips, uuid)', 'execute')
    or has_function_privilege('anon', 'public.open_trip(text)', 'execute')
    or not has_function_privilege('service_role', 'public.public_trip(text)', 'execute') then raise exception 'T14 access is wrong'; end if;

  raise exception 'TRIPS_TESTS_PASSED';
end $$;

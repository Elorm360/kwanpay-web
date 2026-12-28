-- Tags, sends and money requests. Run after the migration; the final RAISE
-- aborts on purpose, so nothing persists. Success: TAGS_TESTS_PASSED.
do $$
declare
  a uuid := gen_random_uuid();
  b uuid := gen_random_uuid();
  c uuid := gen_random_uuid();
  r record;
  n integer;
  req uuid;
  bad text;
  h1 text := repeat('a', 64);
  h2 text := repeat('b', 64);
begin
  insert into auth.users (id, email, aud, role, instance_id)
  select u, u || '@test.invalid', 'authenticated', 'authenticated', '00000000-0000-0000-0000-000000000000'
  from unnest(array[a, b, c]) u;
  insert into public.profiles (id, full_name) values (a, 'Test Ama'), (b, 'Test Kofi'), (c, 'Test Esi')
  on conflict (id) do update set full_name = excluded.full_name;
  insert into public.wallets (id, wallet_id, balance, status, currency)
  values (a, 'KWPTAGA', 0, 'Active', 'USD'), (b, 'KWPTAGB', 0, 'Active', 'USD'), (c, 'KWPTAGC', 0, 'Active', 'USD')
  on conflict (id) do update set status = 'Active';
  insert into public.user_stellar_wallets (user_id, provider_wallet_id, network, address, activated_at) values
    (a, 'wa-test-a', 'StellarTestnet', 'G' || repeat('A', 55), now()),
    (b, 'wa-test-b', 'StellarTestnet', 'G' || repeat('B', 55), now());

  -- 1. Choosing tags
  perform set_config('request.jwt.claims', json_build_object('sub', a, 'role', 'authenticated')::text, true);
  foreach bad in array array['ab', '1ama', 'ama mensah', 'a__b', 'ama_', repeat('a', 21), 'kwanpay', 'kwanpay_support',
                             'kw4np4y', 'supp0rt_gh', 'admin', 'mtn_momo', 'áma', ''] loop
    begin
      perform public.set_my_tag(bad);
      raise exception 'T1 % was allowed', bad;
    exception when others then
      if sqlerrm like 'T1%' then raise; end if;
    end;
  end loop;
  if public.set_my_tag('@Zz_TestAma') <> 'zz_testama' then raise exception 'T1 not normalised'; end if;
  begin
    perform public.set_my_tag('zz_other');
    raise exception 'T1 changed too soon';
  exception when others then
    if sqlerrm not like '%30 days%' then raise; end if;
  end;

  perform set_config('request.jwt.claims', json_build_object('sub', b, 'role', 'authenticated')::text, true);
  begin
    perform public.set_my_tag('zztestama');
    raise exception 'T1 lookalike was allowed';
  exception when others then
    if sqlerrm not like '%available%' then raise; end if;
  end;
  perform public.set_my_tag('zz_testkofi');

  -- 2. A tag given up is never reused
  update public.wallet_tags set changed_at = now() - interval '31 days' where user_id = b;
  perform public.set_my_tag('zz_kofi2');
  perform set_config('request.jwt.claims', json_build_object('sub', c, 'role', 'authenticated')::text, true);
  begin
    perform public.set_my_tag('zz_testkofi');
    raise exception 'T2 old tag was reused';
  exception when others then
    if sqlerrm not like '%available%' then raise; end if;
  end;
  perform public.set_my_tag('zz_esi');

  -- 3. Finding people
  select * into r from public.find_tag('@ZZ_kofi2');
  if r.full_name <> 'Test Kofi' or not r.can_receive then raise exception 'T3 find: %', r; end if;
  if exists (select 1 from public.find_tag('zz_esi')) then raise exception 'T3 found yourself'; end if;
  if exists (select 1 from public.find_tag('zz_nobody')) then raise exception 'T3 found nobody'; end if;

  -- 4. Sends: refusals
  begin
    perform public.start_person_transfer(a, 'zz_esi', 5, 'KWP-TXN-TAGTEST-0');
    raise exception 'T4 sent to someone with no wallet';
  exception when others then if sqlerrm not like '%set up their wallet%' then raise; end if; end;
  begin
    perform public.start_person_transfer(a, 'zz_testama', 5, 'KWP-TXN-TAGTEST-0');
    raise exception 'T4 sent to self';
  exception when others then if sqlerrm not like '%own tag%' then raise; end if; end;
  begin
    perform public.start_person_transfer(a, 'zz_kofi2', 5.001, 'KWP-TXN-TAGTEST-0');
    raise exception 'T4 bad amount';
  exception when others then if sqlerrm not like 'Enter an amount%' then raise; end if; end;

  -- 5. A retry checks, and never sends again while the first may land
  select * into r from public.start_person_transfer(a, 'zz_kofi2', 5, 'KWP-TXN-TAGTEST-1', '  taxi   share ');
  if not r.may_send or (r.transfer).note <> 'taxi share' then raise exception 'T5 start: %', r; end if;
  select * into r from public.start_person_transfer(a, 'zz_kofi2', 5, 'kwp-txn-tagtest-1');
  if r.may_send then raise exception 'T5 a quick retry could send twice'; end if;
  begin
    perform public.start_person_transfer(a, 'zz_kofi2', 6, 'KWP-TXN-TAGTEST-1');
    raise exception 'T5 same reference, new amount';
  exception when others then if sqlerrm not like '%already used%' then raise; end if; end;
  begin
    perform public.start_person_transfer(a, 'zz_kofi2', 5, 'KWP-TXN-TAGTEST-2');
    raise exception 'T5 second send while one waits';
  exception when others then if sqlerrm not like '%still being confirmed%' then raise; end if; end;
  if exists (select 1 from public.person_transfers_due() d where d.reference = 'KWP-TXN-TAGTEST-1') then
    raise exception 'T5 due too soon';
  end if;
  update public.person_transfers set last_try_at = now() - interval '7 minutes' where reference = 'KWP-TXN-TAGTEST-1';
  if not exists (select 1 from public.person_transfers_due() d where d.reference = 'KWP-TXN-TAGTEST-1') then
    raise exception 'T5 not due';
  end if;
  select * into r from public.start_person_transfer(a, 'zz_kofi2', 5, 'KWP-TXN-TAGTEST-1');
  if not r.may_send then raise exception 'T5 an expired send could not be retried'; end if;
  perform public.fail_person_transfer('KWP-TXN-TAGTEST-1', true);
  if (select status from public.person_transfers where reference = 'KWP-TXN-TAGTEST-1') <> 'pending' then
    raise exception 'T5 the worker failed a send that was just retried';
  end if;

  -- 6. Completed once, for both people, with one notification
  perform public.complete_person_transfer('KWP-TXN-TAGTEST-1', h1);
  perform public.complete_person_transfer('KWP-TXN-TAGTEST-1', h1);
  select count(*) into n from public.transactions where reference in ('KWP-TXN-TAGTEST-1', 'KWP-TXN-TAGTEST-1-R') and status = 'Completed';
  if n <> 2 then raise exception 'T6 % activity rows', n; end if;
  select * into r from public.transactions where reference = 'KWP-TXN-TAGTEST-1-R';
  if r.wallet_id <> b or r.description <> 'Test Ama · @zz_testama · taxi share' then raise exception 'T6 receive: %', r; end if;
  select * into r from public.notifications where user_id = b and kind = 'transfer_received';
  if r.title <> 'You received USDC 5.00' or r.body not like 'From Test Ama%' then raise exception 'T6 notice: %', r; end if;
  begin
    perform public.fail_person_transfer('KWP-TXN-TAGTEST-1');
    if (select status from public.transactions where reference = 'KWP-TXN-TAGTEST-1') <> 'Completed' then
      raise exception 'T6 completed send was failed';
    end if;
  end;

  -- 7. Requests: ask, pay once, and the right person only
  perform set_config('request.jwt.claims', json_build_object('sub', b, 'role', 'authenticated')::text, true);
  req := public.request_money('zz_testama', 12.5, 'Lunch');
  if not exists (select 1 from public.notifications where user_id = a and kind = 'money_requested' and title = '@zz_kofi2 asks for USDC 12.50') then
    raise exception 'T7 no notice';
  end if;
  begin
    perform public.start_person_transfer(a, 'zz_kofi2', 1, 'KWP-TXN-TAGTEST-3', null, req);
    raise exception 'T7 paid the wrong amount';
  exception when others then if sqlerrm not like '%match the request%' then raise; end if; end;
  begin
    perform public.start_person_transfer(c, 'zz_kofi2', 12.5, 'KWP-TXN-TAGTEST-3', null, req);
    raise exception 'T7 someone else paid it';
  exception when others then if sqlerrm not like '%match the request%' then raise; end if; end;
  perform public.start_person_transfer(a, 'zz_kofi2', 12.5, 'KWP-TXN-TAGTEST-3', null, req);
  begin
    perform public.close_money_request(req);
    raise exception 'T7 cancelled while being paid';
  exception when others then if sqlerrm not like '%being paid%' then raise; end if; end;
  perform public.fail_person_transfer('KWP-TXN-TAGTEST-3');
  perform public.start_person_transfer(a, 'zz_kofi2', 12.5, 'KWP-TXN-TAGTEST-4', null, req);
  perform public.complete_person_transfer('KWP-TXN-TAGTEST-4', h2);
  if (select status from public.money_requests where id = req) <> 'paid' then raise exception 'T7 not marked paid'; end if;
  begin
    perform public.start_person_transfer(a, 'zz_kofi2', 12.5, 'KWP-TXN-TAGTEST-5', null, req);
    raise exception 'T7 paid twice';
  exception when others then if sqlerrm not like '%no longer open%' then raise; end if; end;

  -- 8. Limits on asking, declining, and strangers
  for n in 1..3 loop req := public.request_money('zz_testama', n); end loop;
  begin
    perform public.request_money('zz_testama', 4);
    raise exception 'T8 fourth open request';
  exception when others then if sqlerrm not like '%3 requests%' then raise; end if; end;
  perform set_config('request.jwt.claims', json_build_object('sub', c, 'role', 'authenticated')::text, true);
  begin
    perform public.close_money_request(req);
    raise exception 'T8 a stranger closed it';
  exception when others then if sqlerrm not like '%not found%' then raise; end if; end;
  if exists (select 1 from public.my_money_requests()) then raise exception 'T8 a stranger sees requests'; end if;
  perform set_config('request.jwt.claims', json_build_object('sub', a, 'role', 'authenticated')::text, true);
  if public.close_money_request(req) <> 'declined' then raise exception 'T8 not declined'; end if;
  if not exists (select 1 from public.notifications where user_id = b and kind = 'request_declined') then
    raise exception 'T8 no decline notice';
  end if;
  select count(*) into n from public.my_money_requests() where incoming and status = 'open' and tag = 'zz_kofi2';
  if n <> 2 then raise exception 'T8 sees % open', n; end if;
  select count(*) into n from public.recent_people() p where p.tag = 'zz_kofi2';
  if n <> 1 then raise exception 'T8 recent people %', n; end if;

  -- 9. A wallet on hold can't send
  insert into public.wallet_holds (wallet_id, reason) values (a, 'test hold');
  begin
    perform public.start_person_transfer(a, 'zz_kofi2', 1, 'KWP-TXN-TAGTEST-6');
    raise exception 'T9 held wallet sent';
  exception when others then if sqlerrm not like '%on hold%' then raise; end if; end;

  -- 10. The app's role can't reach the money functions or the tables
  if has_function_privilege('authenticated', 'public.start_person_transfer(uuid,text,numeric,text,text,uuid)', 'execute')
    or has_function_privilege('authenticated', 'public.complete_person_transfer(text,text)', 'execute')
    or has_function_privilege('authenticated', 'public.fail_person_transfer(text,boolean)', 'execute')
    or has_function_privilege('authenticated', 'public.person_name(uuid)', 'execute')
    or has_function_privilege('anon', 'public.find_tag(text)', 'execute')
    or has_table_privilege('authenticated', 'public.person_transfers', 'select')
    or has_table_privilege('authenticated', 'public.money_requests', 'select')
    or has_table_privilege('authenticated', 'public.wallet_tags', 'insert') then
    raise exception 'T10 too much access';
  end if;

  -- 11. Deleting an account keeps its tag out of reach
  delete from auth.users where id = c;
  if not exists (select 1 from public.retired_tags where tag_key = 'zzesi') then raise exception 'T11 tag freed'; end if;

  -- 12. A send still finishes if the other person deletes their account
  delete from public.wallet_holds where wallet_id = a;
  perform public.start_person_transfer(a, 'zz_kofi2', 1, 'KWP-TXN-TAGTEST-7');
  delete from auth.users where id = b;
  perform public.complete_person_transfer('KWP-TXN-TAGTEST-7', repeat('c', 64));
  if (select status from public.transactions where reference = 'KWP-TXN-TAGTEST-7') <> 'Completed' then
    raise exception 'T12 sender left waiting';
  end if;

  raise exception 'TAGS_TESTS_PASSED';
end $$;

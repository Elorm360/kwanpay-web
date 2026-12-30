-- Who can take one of the wallets the provider plan allows.
-- Success message: WALLET_LIMITS_TESTS_PASSED.
do $$
declare
  p uuid[] := array(select gen_random_uuid() from generate_series(1, 6));
  answer text;
  c integer;
begin
  delete from public.wallet_places;
  delete from public.system_alerts;
  update public.wallet_limits set total = 5, people_per_day = 2;
  insert into auth.users (id, email, email_confirmed_at)
    select x, x || '@test.invalid', now() from unnest(p) x;
  insert into public.profiles (id, full_name, country, phone) select x, 'Tester', 'Ghana', '+233240000001' from unnest(p) x
    on conflict (id) do update set country = excluded.country, phone = excluded.phone;

  -- T1: an account that isn't finished gets nothing, as on 30 December 2026.
  delete from public.profiles where id = p[1];
  if public.reserve_wallet_place('person', p[1]::text) <> 'setup' then raise exception 'T1 no profile'; end if;
  insert into public.profiles (id, country, phone) values (p[1], 'Ghana', '  ');
  if public.reserve_wallet_place('person', p[1]::text) <> 'setup' then raise exception 'T1 no phone'; end if;
  update public.profiles set phone = '+233240000001' where id = p[1];
  update auth.users set email_confirmed_at = null where id = p[1];
  if public.reserve_wallet_place('person', p[1]::text) <> 'setup' then raise exception 'T1 no email'; end if;
  update auth.users set email_confirmed_at = now(), banned_until = now() + interval '1 day' where id = p[1];
  if public.reserve_wallet_place('person', p[1]::text) <> 'setup' then raise exception 'T1 blocked'; end if;
  update auth.users set banned_until = null where id = p[1];
  if exists (select 1 from public.wallet_places) then raise exception 'T1 a refusal used a place'; end if;

  -- T2: trying again takes one place, not two.
  for i in 1..3 loop
    if public.reserve_wallet_place('person', p[1]::text) <> 'ok' then raise exception 'T2 refused'; end if;
  end loop;
  perform public.settle_wallet_place('person', p[1]::text, true);
  if public.wallets_used() <> 1 then raise exception 'T2 % places used', public.wallets_used(); end if;

  -- T3: a wallet that certainly wasn't made gives its place back; a made one never does.
  perform public.reserve_wallet_place('person', p[2]::text);
  perform public.settle_wallet_place('person', p[2]::text, false);
  perform public.settle_wallet_place('person', p[1]::text, false);
  if public.wallets_used() <> 1 then raise exception 'T3 % places used', public.wallets_used(); end if;

  -- T4: two people a day, but whoever already has one is never refused.
  if public.reserve_wallet_place('person', p[2]::text) <> 'ok' then raise exception 'T4 second refused'; end if;
  perform public.settle_wallet_place('person', p[2]::text, true);
  if public.reserve_wallet_place('person', p[3]::text) <> 'today' then raise exception 'T4 third allowed'; end if;
  if public.reserve_wallet_place('person', p[1]::text) <> 'ok' then raise exception 'T4 existing refused'; end if;
  -- An approved business isn't held up by it.
  if public.reserve_wallet_place('business', 'b1') <> 'ok' then raise exception 'T4 business refused'; end if;
  perform public.settle_wallet_place('business', 'b1', true);

  -- T5: alerts, once each.
  perform public.check_wallet_places();
  perform public.check_wallet_places();
  select count(*) into c from public.system_alerts where kind in ('wallets_low', 'wallets_today') and resolved_at is null;
  if c <> 2 then raise exception 'T5 % alerts instead of 2', c; end if;
  if not exists (select 1 from public.system_alerts where kind = 'wallets_low' and body like '%room for 2 more out of 5%') then
    raise exception 'T5 the message is wrong';
  end if;

  -- T6: a day later there is room again, until the plan is full.
  update public.wallet_places set reserved_at = reserved_at - interval '25 hours';
  perform public.check_wallet_places();
  if exists (select 1 from public.system_alerts where kind = 'wallets_today' and resolved_at is null) then
    raise exception 'T6 still paused';
  end if;
  if public.reserve_wallet_place('person', p[3]::text) <> 'ok' then raise exception 'T6 refused'; end if;
  perform public.settle_wallet_place('person', p[3]::text, true);
  if public.reserve_wallet_place('person', p[4]::text) <> 'ok' then raise exception 'T6 last place refused'; end if;
  if public.reserve_wallet_place('person', p[5]::text) <> 'full' then raise exception 'T6 over the plan'; end if;
  if public.reserve_wallet_place('business', 'b2') <> 'full' then raise exception 'T6 business over the plan'; end if;
  perform public.check_wallet_places();
  if not exists (select 1 from public.system_alerts where kind = 'wallets_full' and resolved_at is null) then
    raise exception 'T6 no alert';
  end if;

  -- T7: a place with no outcome comes back after an hour, and deleting an
  -- account doesn't bring its wallet back.
  update public.wallet_places set reserved_at = now() - interval '61 minutes' where created_at is null;
  if public.wallets_used() <> 4 then raise exception 'T7 % places used', public.wallets_used(); end if;
  delete from auth.users where id = p[1];
  if public.wallets_used() <> 4 then raise exception 'T7 a deleted account freed a wallet'; end if;

  -- T8: only the server can ask, and nobody can read or change the limits.
  if has_function_privilege('authenticated', 'public.reserve_wallet_place(text, text)', 'execute')
    or has_function_privilege('anon', 'public.settle_wallet_place(text, text, boolean)', 'execute')
    or not has_function_privilege('service_role', 'public.reserve_wallet_place(text, text)', 'execute')
    or has_table_privilege('authenticated', 'public.wallet_limits', 'select')
    or has_table_privilege('service_role', 'public.wallet_limits', 'update') then
    raise exception 'T8 access is wrong';
  end if;

  raise exception 'WALLET_LIMITS_TESTS_PASSED';
end $$;

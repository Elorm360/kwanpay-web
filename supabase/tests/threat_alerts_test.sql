-- Break-in alerts, starting with what really happened on 30 December 2026.
-- Success message: THREAT_ALERTS_TESTS_PASSED.
do $$
declare
  me uuid := gen_random_uuid();
  boss uuid := gen_random_uuid();
  c integer;
begin
  delete from public.system_alerts;
  delete from public.system_monitors;
  delete from public.alert_recipients;
  delete from public.notifications;
  delete from public.rate_limits;
  update auth.users set created_at = now() - interval '1 day';
  insert into auth.users (id, email, created_at) values
    (me, 'me@test.invalid', now() - interval '1 day'), (boss, 'boss@test.invalid', now() - interval '1 day');
  insert into public.admin_users (id, email, display_name, role) values (boss, 'boss@test.invalid', 'Boss', 'owner');
  insert into public.alert_recipients (user_id) values (me);

  -- T1: the real visit: one message each, however often it is seen.
  for i in 1..3 loop
    perform public.record_threats('[{"kind":"probing","ip":"192.0.2.7","place":"US","count":71},
      {"kind":"blocked_account","ip":"192.0.2.7","place":"","count":2}]');
  end loop;
  select count(*) into c from public.notifications where user_id = me;
  if c <> 2 then raise exception 'T1 % messages instead of 2', c; end if;
  if not exists (select 1 from public.notifications where user_id = me and title = 'Someone is probing KwanPay'
      and body like '%192.0.2.7 (US) was refused 71 things%') then
    raise exception 'T1 the message is wrong: %', (select body from public.notifications limit 1);
  end if;

  -- T2: it closes by itself an hour later, quietly, and a new visit alerts.
  update public.system_alerts set last_seen_at = now() - interval '59 minutes';
  perform public.check_threats();
  if exists (select 1 from public.system_alerts where resolved_at is not null) then raise exception 'T2 closed too soon'; end if;
  update public.system_alerts set last_seen_at = now() - interval '61 minutes';
  perform public.check_threats();
  if exists (select 1 from public.system_alerts where resolved_at is null) then raise exception 'T2 did not close'; end if;
  select count(*) into c from public.notifications;
  if c <> 2 then raise exception 'T2 closing sent a message'; end if;
  perform public.record_threats('[{"kind":"probing","ip":"192.0.2.7","place":"US","count":8}]');
  select count(*) into c from public.notifications;
  if c <> 3 then raise exception 'T2 a new visit was not reported'; end if;

  -- T3: many addresses at once do not flood the phone, and junk is ignored.
  delete from public.system_alerts;
  delete from public.notifications;
  perform public.record_threats((select jsonb_agg(jsonb_build_object('kind', 'probing', 'ip', '198.51.100.' || n, 'place', null, 'count', 6))
    from generate_series(1, 40) n));
  select count(*) into c from public.notifications;
  if c <> 5 then raise exception 'T3 % messages from 40 addresses', c; end if;
  perform public.record_threats('[{"kind":"something","ip":"192.0.2.8","count":9}, {"kind":"probing","ip":"","count":9}, {"kind":"probing"}]');
  perform public.record_threats('[]');
  select count(*) into c from public.notifications;
  if c <> 5 then raise exception 'T3 junk was reported'; end if;

  -- T4: admin sign-in. Four wrong passwords are quiet, five are not, and one
  -- person's five tries send one message, not one more for their address.
  delete from public.system_alerts;
  delete from public.notifications;
  insert into public.rate_limits values ('email:boss@test.invalid', 4, now() + interval '9 minutes'),
    ('ip:192.0.2.9', 4, now() + interval '9 minutes'), ('email:stranger@test.invalid', 5, now() + interval '9 minutes');
  perform public.check_threats();
  if exists (select 1 from public.system_alerts) then raise exception 'T4 alerted too soon'; end if;
  update public.rate_limits set count = 5;
  perform public.check_threats();
  if (select array_agg(title) from public.notifications) <> array['Wrong admin passwords'] then
    raise exception 'T4 wrong messages: %', (select array_agg(title) from public.notifications);
  end if;
  delete from public.system_alerts;
  delete from public.notifications;
  delete from public.rate_limits where key = 'email:boss@test.invalid';
  perform public.check_threats();
  if (select array_agg(title) from public.notifications) <> array['Someone is trying the admin sign-in'] then
    raise exception 'T4 an address was missed: %', (select array_agg(title) from public.notifications);
  end if;
  delete from public.rate_limits;
  delete from public.system_alerts;
  delete from public.notifications;
  insert into public.rate_limits values ('two-step:' || boss, 3, now() + interval '9 minutes');
  perform public.check_threats();
  if (select array_agg(title) from public.notifications) <> array['Someone may know an admin password'] then
    raise exception 'T4 code guessing was missed';
  end if;
  delete from public.rate_limits;

  -- T5: sign-ups. Nine in an hour are quiet, ten are not.
  delete from public.system_alerts;
  insert into auth.users (id, email, created_at)
    select gen_random_uuid(), 'new' || n || '@test.invalid', now() from generate_series(1, 9) n;
  perform public.check_threats();
  if exists (select 1 from public.system_alerts) then raise exception 'T5 nine sign-ups alerted'; end if;
  insert into auth.users (id, email, created_at) values (gen_random_uuid(), 'new10@test.invalid', now());
  perform public.check_threats();
  if not exists (select 1 from public.system_alerts where kind = 'sign_up_jump') then raise exception 'T5 ten sign-ups were quiet'; end if;

  -- T6: the log check failing three times in a row says so, and clears.
  delete from public.system_alerts;
  update auth.users set created_at = now() - interval '1 day';
  for i in 1..2 loop
    perform public.record_monitor_results('[{"name":"security_logs","ok":false,"detail":"The log service answered with error 401."}]');
  end loop;
  perform public.check_threats();
  if exists (select 1 from public.system_alerts where kind = 'security_logs') then raise exception 'T6 alerted too soon'; end if;
  perform public.record_monitor_results('[{"name":"security_logs","ok":false,"detail":"The log service answered with error 401."}]');
  perform public.check_threats();
  if not exists (select 1 from public.system_alerts where kind = 'security_logs' and resolved_at is null) then raise exception 'T6 was quiet'; end if;
  perform public.record_monitor_results('[{"name":"security_logs","ok":true,"detail":""}]');
  if exists (select 1 from public.system_alerts where kind = 'security_logs' and resolved_at is null) then raise exception 'T6 did not clear'; end if;

  -- T7: only the server can report, and nobody else can reach any of it.
  if exists (select 1 from unnest(array['anon', 'authenticated']) r,
      unnest(array['public.record_threats(jsonb)', 'public.check_threats()', 'public.see_threat(text,text,text,text)']) f
      where has_function_privilege(r, f, 'execute'))
    or has_function_privilege('service_role', 'public.check_threats()', 'execute')
    or not has_function_privilege('service_role', 'public.record_threats(jsonb)', 'execute') then
    raise exception 'T7 the wrong people can reach this';
  end if;

  raise exception 'THREAT_ALERTS_TESTS_PASSED';
end $$;

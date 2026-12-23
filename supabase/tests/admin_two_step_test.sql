-- Test of admin two-step recovery. Run after the migration; the final RAISE
-- aborts it on purpose, so nothing persists whether the tests pass or fail.
-- Success message: ADMIN_TWO_STEP_TESTS_PASSED.
do $$
declare
  boss uuid := gen_random_uuid();
  helper uuid := gen_random_uuid();
  h1 text := repeat('a', 64);
begin
  insert into auth.users (id, email, aud, role, instance_id)
  select u, u || '@test.invalid', 'authenticated', 'authenticated', '00000000-0000-0000-0000-000000000000'
  from unnest(array[boss, helper]) u;
  insert into public.admin_users (id, email, display_name, role, recovery_code_hash) values
    (boss, 'boss@test.invalid', 'Test Boss', 'owner', h1),
    (helper, 'helper@test.invalid', 'Test Helper', 'admin', repeat('b', 64));
  insert into auth.mfa_factors (id, user_id, friendly_name, factor_type, status, created_at, updated_at)
  select gen_random_uuid(), u, 'x', 'totp', 'verified', now(), now() from unnest(array[boss, helper]) u;
  update public.admin_users set two_step_email = true where id = boss;
  insert into public.alert_recipients (user_id) values (boss);

  -- A wrong code, or someone else's, changes nothing.
  if public.admin_use_recovery_code(boss, repeat('b', 64)) or public.admin_use_recovery_code(boss, null) then
    raise exception 'T1 a wrong code worked';
  end if;
  if (select count(*) from auth.mfa_factors where user_id in (boss, helper)) <> 2 then
    raise exception 'T1 a wrong code removed an authenticator';
  end if;

  -- The right one works once, for that admin only.
  if not public.admin_use_recovery_code(boss, h1) then raise exception 'T2 the right code failed'; end if;
  if public.admin_use_recovery_code(boss, h1) then raise exception 'T2 the code worked twice'; end if;
  if exists (select 1 from auth.mfa_factors where user_id = boss)
    or not exists (select 1 from auth.mfa_factors where user_id = helper) then
    raise exception 'T2 the wrong authenticator was removed';
  end if;
  if (select sessions_valid_after from public.admin_users where id = boss) <> now() then
    raise exception 'T2 old sessions still work';
  end if;
  if not exists (select 1 from public.notifications where user_id = boss and title = 'Admin two-step sign-in was reset') then
    raise exception 'T2 nobody was told';
  end if;

  if (select two_step_email from public.admin_users where id = boss) then raise exception 'T2 email codes were not cleared'; end if;

  -- Only an owner resets someone's.
  begin
    perform public.admin_reset_two_step(helper, boss);
    raise exception 'T3 an admin reset an owner';
  exception when others then
    if sqlerrm <> 'Only an owner can do this' then raise; end if;
  end;
  perform public.admin_reset_two_step(boss, helper);
  if exists (select 1 from auth.mfa_factors where user_id = helper)
    or (select recovery_code_hash from public.admin_users where id = helper) is not null then
    raise exception 'T3 the reset did not happen';
  end if;

  -- A disabled admin's code is no use.
  update public.admin_users set recovery_code_hash = h1, is_active = false where id = helper;
  if public.admin_use_recovery_code(helper, h1) then raise exception 'T4 a disabled admin recovered'; end if;

  if exists (
    select 1 from unnest(array['anon', 'authenticated']) r, unnest(array[
      'public.clear_admin_two_step(uuid,text)', 'public.admin_use_recovery_code(uuid,text)',
      'public.admin_reset_two_step(uuid,uuid)']) f
    where has_function_privilege(r, f, 'execute')
  ) or has_function_privilege('service_role', 'public.clear_admin_two_step(uuid,text)', 'execute') then
    raise exception 'T5 someone has access they should not have';
  end if;

  raise exception 'ADMIN_TWO_STEP_TESTS_PASSED';
end;
$$;

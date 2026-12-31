-- The complete list of functions that run with full rights and that people
-- can call. Adding one on purpose? Add it here too, so nothing opens by
-- accident. Success message: OPEN_FUNCTIONS_TESTS_PASSED.
do $$
declare
  allowed text[] := array[
    'cancel_payment_request', 'cancel_trip', 'close_money_request', 'create_payment_request', 'create_trip', 'find_tag',
    'get_my_kyc_status', 'get_payment_request_for_payer', 'list_kwanpay_businesses',
    'mark_notifications_read', 'my_money_requests', 'my_trips', 'open_trip', 'recent_people', 'register_business',
    'register_device_token', 'request_money', 'set_my_tag', 'submit_app_feedback',
    'submit_kyc_documents', 'trip_payment_code', 'unregister_device_token'];
  extra text;
  missing text;
begin
  select string_agg(p.proname, ', ') into extra from pg_proc p
  where p.pronamespace = 'public'::regnamespace and p.prosecdef
    and (has_function_privilege('anon', p.oid, 'execute')
      or (has_function_privilege('authenticated', p.oid, 'execute') and p.proname <> all (allowed)));
  if extra is not null then raise exception 'T1 open to people but not on the list: %', extra; end if;

  select string_agg(a, ', ') into missing from unnest(allowed) a
  where not exists (select 1 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = a
    and has_function_privilege('authenticated', p.oid, 'execute'));
  if missing is not null then raise exception 'T2 the app needs these, but they are closed: %', missing; end if;

  raise exception 'OPEN_FUNCTIONS_TESTS_PASSED';
end $$;

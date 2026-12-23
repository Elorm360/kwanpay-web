-- Admins can choose a code by email as their second step, in place of an
-- authenticator app. Set once they have entered one; a reset clears it, so
-- they choose again. An authenticator, when there is one, always wins.

alter table public.admin_users add column two_step_email boolean not null default false;
comment on column public.admin_users.two_step_email is
  'This admin''s second step is a code sent to their email.';

create or replace function public.clear_admin_two_step(p_admin_id uuid, p_how text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  who text;
begin
  update public.admin_users
  set recovery_code_hash = null, two_step_email = false, sessions_valid_after = now()
  where id = p_admin_id
  returning email into who;
  delete from auth.mfa_factors where user_id = p_admin_id;
  perform public.notify_alert_recipients(
    'Admin two-step sign-in was reset',
    left(who, 120) || ', ' || p_how || '. If you don''t recognise this, change that admin''s password now.',
    'two-step:' || gen_random_uuid());
end;
$$;

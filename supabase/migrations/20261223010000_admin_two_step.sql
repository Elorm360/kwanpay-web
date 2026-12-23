-- Two-step sign-in for admins.
--
-- The authenticator itself is Supabase Auth's (auth.mfa_factors). This adds
-- what it lacks: one recovery code per admin for a lost phone, kept only as
-- a hash, and a way for an owner to reset another admin's. Either one
-- removes the authenticator, ends the admin's sessions, and tells everyone
-- who gets problem alerts. The next sign-in sets up a new authenticator and
-- a new recovery code.

alter table public.admin_users
  add column recovery_code_hash text check (recovery_code_hash ~ '^[0-9a-f]{64}$');
comment on column public.admin_users.recovery_code_hash is
  'SHA-256 of the code that replaces a lost authenticator. Null once used.';

create function public.clear_admin_two_step(p_admin_id uuid, p_how text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  who text;
begin
  update public.admin_users
  set recovery_code_hash = null, sessions_valid_after = now()
  where id = p_admin_id
  returning email into who;
  delete from auth.mfa_factors where user_id = p_admin_id;
  perform public.notify_alert_recipients(
    'Admin two-step sign-in was reset',
    left(who, 120) || ', ' || p_how || '. If you don''t recognise this, change that admin''s password now.',
    'two-step:' || gen_random_uuid());
end;
$$;

-- True if the code was right. It works once.
create function public.admin_use_recovery_code(p_admin_id uuid, p_code_hash text)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform 1 from public.admin_users
  where id = p_admin_id and is_active and recovery_code_hash = p_code_hash
  for update;
  if not found then
    return false;
  end if;
  perform public.clear_admin_two_step(p_admin_id, 'with the recovery code');
  return true;
end;
$$;

create function public.admin_reset_two_step(p_actor_id uuid, p_admin_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not exists (select 1 from public.admin_users
      where id = p_actor_id and is_active and role = 'owner') then
    raise exception 'Only an owner can do this';
  end if;
  if not exists (select 1 from public.admin_users where id = p_admin_id) then
    raise exception 'Administrator not found';
  end if;
  perform public.clear_admin_two_step(p_admin_id, 'by an owner');
end;
$$;

revoke all on function public.clear_admin_two_step(uuid, text) from public, anon, authenticated, service_role;
revoke all on function public.admin_use_recovery_code(uuid, text) from public, anon, authenticated;
revoke all on function public.admin_reset_two_step(uuid, uuid) from public, anon, authenticated;
grant execute on function public.admin_use_recovery_code(uuid, text) to service_role;
grant execute on function public.admin_reset_two_step(uuid, uuid) to service_role;

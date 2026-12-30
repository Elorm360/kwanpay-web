-- Alerts for someone looking for a way in, using the problem alerts that
-- already exist (docs/ALERTS.md). Two sources:
--
-- 1. system-monitor reads the request logs and reports to record_threats().
-- 2. check_threats() looks at what the database knows itself: wrong admin
--    passwords and codes, and jumps in sign-ups.
--
-- A threat closes by itself an hour after it was last seen, without a
-- message: "no longer a problem" would be a promise nobody can make.

alter table public.system_monitors drop constraint system_monitors_name_check;
alter table public.system_monitors add constraint system_monitors_name_check
  check (name in ('wallet_service', 'payment_network', 'sponsor_balance', 'security_logs'));

alter table public.system_alerts add column last_seen_at timestamptz not null default now();
comment on column public.system_alerts.last_seen_at is
  'For threats: when it was last noticed. Other alerts stay open until fixed.';

create function public.see_threat(p_kind text, p_subject text, p_title text, p_body text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  update public.system_alerts set last_seen_at = now()
  where kind = p_kind and subject = p_subject and resolved_at is null;
  if found then return; end if;
  -- An attack from many addresses must not flood anyone's phone.
  if (select count(*) from public.system_alerts where kind = p_kind and resolved_at is null) >= 5 then
    return;
  end if;
  perform public.open_alert(p_kind, p_subject, p_title, p_body);
end;
$$;

-- What system-monitor found: [{"kind", "ip", "place", "count"}, ...].
create function public.record_threats(p_findings jsonb)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  f record;
  origin text;
begin
  for f in
    select r.kind, left(r.ip, 45) as ip, left(coalesce(r.place, ''), 2) as place, r.count
    from jsonb_to_recordset(p_findings) as r(kind text, ip text, place text, count integer)
    where coalesce(r.ip, '') <> ''
    order by r.count desc
    limit 15
  loop
    origin := f.ip || case when f.place <> '' then ' (' || f.place || ')' else '' end;
    if f.kind = 'probing' then
      perform public.see_threat('probing', f.ip, 'Someone is probing KwanPay',
        'Someone at ' || origin || ' was refused ' || f.count
          || ' things the app never asks for. They may be looking for a way in.');
    elsif f.kind = 'blocked_account' then
      perform public.see_threat('blocked_account', f.ip, 'A blocked account tried to sign in',
        'Someone at ' || origin || ' tried a blocked account and was refused.');
    elsif f.kind = 'password_guessing' then
      perform public.see_threat('password_guessing', f.ip, 'Someone may be guessing passwords',
        f.count || ' wrong passwords came from ' || origin || ' in under half an hour.');
    end if;
  end loop;
end;
$$;

create function public.check_threats()
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  item record;
  joined integer;
  logs public.system_monitors;
begin
  -- Admin sign-in. The website counts failures here for 15 minutes and
  -- clears them when the person gets in, so what is left is unexplained.
  for item in
    select a.email, r.count from public.rate_limits r
    join public.admin_users a on r.key = 'email:' || lower(a.email)
    where a.is_active and r.count >= 5 and r.reset_at > now() - interval '10 minutes'
  loop
    perform public.see_threat('admin_guessing', item.email, 'Wrong admin passwords',
      'Someone got the admin password for ' || item.email || ' wrong ' || item.count
        || ' times. Sign-in is paused for that email for up to 15 minutes.');
  end loop;
  for item in
    select a.email, r.count from public.rate_limits r
    join public.admin_users a on r.key = 'two-step:' || a.id
    where a.is_active and r.count >= 3 and r.reset_at > now() - interval '10 minutes'
  loop
    perform public.see_threat('admin_guessing', item.email || ' code', 'Someone may know an admin password',
      'The right password for ' || item.email || ' was used, then ' || item.count
        || ' codes were tried without getting in. If that wasn''t you, change the password now.');
  end loop;
  -- One address trying other emails, admin or not. Skipped when the same
  -- tries were just reported above.
  for item in
    select substr(r.key, 4) as ip, r.count from public.rate_limits r
    where r.key like 'ip:%' and r.count >= 5 and r.reset_at > now() - interval '10 minutes'
      and not exists (select 1 from public.system_alerts s
        where s.kind = 'admin_guessing' and s.subject like '%@%' and s.last_seen_at = now())
    order by r.count desc limit 5
  loop
    perform public.see_threat('admin_guessing', item.ip, 'Someone is trying the admin sign-in',
      'Someone at ' || left(item.ip, 45) || ' failed to sign in to the admin area ' || item.count || ' times.');
  end loop;

  select count(*) into joined from auth.users where created_at > now() - interval '1 hour';
  if joined >= 10 then
    perform public.see_threat('sign_up_jump', '', 'Sign-ups have jumped',
      joined || ' accounts were made in the last hour. If you didn''t just invite people, they may be fake.');
  end if;

  -- The log check itself. Absent until its key is set.
  select * into logs from public.system_monitors where name = 'security_logs';
  if logs.failures >= 3 then
    perform public.open_alert('security_logs', '', 'The break-in check has stopped',
      'Nothing is reading the request logs. Its key may have expired. ' || logs.detail);
  end if;

  update public.system_alerts set resolved_at = now()
  where kind in ('probing', 'blocked_account', 'password_guessing', 'admin_guessing', 'sign_up_jump')
    and resolved_at is null and last_seen_at < now() - interval '1 hour';
end;
$$;

create or replace function public.system_monitor_tick()
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform public.call_background_function('system-monitor');
  perform public.check_system();
  perform public.check_threats();
end;
$$;

revoke all on function public.see_threat(text, text, text, text), public.record_threats(jsonb), public.check_threats()
  from public, anon, authenticated, service_role;
grant execute on function public.record_threats(jsonb) to service_role;

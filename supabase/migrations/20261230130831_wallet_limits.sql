-- The wallet provider's plan allows a fixed number of wallets, and anyone
-- who signed up could take one. Now a person must have finished setting up
-- their account, only so many people a day get one, and admins hear when
-- few are left. See docs/RECOVERABLE_WALLETS.md.

create table public.wallet_limits (
  only_row boolean primary key default true check (only_row),
  total integer not null check (total >= 0),
  people_per_day integer not null check (people_per_day >= 0)
);
insert into public.wallet_limits (total, people_per_day) values (10, 2);
comment on table public.wallet_limits is
  'How many wallets the provider plan allows, and how many new people get one in 24 hours. Raise total after upgrading the plan.';

-- One row per wallet asked for. No link to the person: deleting an account
-- does not delete its wallet at the provider, so it still counts.
create table public.wallet_places (
  kind text not null check (kind in ('person', 'business', 'sponsor', 'demo')),
  subject text not null,
  reserved_at timestamptz not null default now(),
  created_at timestamptz,
  primary key (kind, subject)
);
comment on table public.wallet_places is
  'Wallets made at the provider (created_at set) or being made right now.';

-- Dated two days back, so the daily count starts fresh.
insert into public.wallet_places (kind, subject, reserved_at, created_at)
  select 'person', user_id::text, now() - interval '2 days', now() - interval '2 days' from public.user_stellar_wallets
  union all
  select 'sponsor', network, now() - interval '2 days', now() - interval '2 days' from public.stellar_sponsor_wallets
  union all
  select case when is_demo then 'demo' else 'business' end, id::text, now() - interval '2 days', now() - interval '2 days'
  from public.businesses where receiving_wallet_id is not null;

alter table public.wallet_limits enable row level security;
alter table public.wallet_places enable row level security;
revoke all on public.wallet_limits, public.wallet_places from public, anon, authenticated, service_role;

-- A place whose outcome never came back is given up after an hour.
create function public.wallets_used()
returns integer
language sql
stable
security definer
set search_path = ''
as $$
  select count(*)::integer from public.wallet_places
  where created_at is not null or reserved_at > now() - interval '1 hour';
$$;

create function public.wallets_for_people_today()
returns integer
language sql
stable
security definer
set search_path = ''
as $$
  select count(*)::integer from public.wallet_places
  where kind = 'person' and reserved_at > now() - interval '24 hours';
$$;

-- Asked before every wallet is made. Returns 'ok', or why not:
-- 'setup' (account not finished), 'today' or 'full'.
create function public.reserve_wallet_place(p_kind text, p_subject text)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  limits public.wallet_limits;
begin
  perform pg_advisory_xact_lock(hashtext('kwanpay.wallet_places'));
  if exists (select 1 from public.wallet_places
             where kind = p_kind and subject = p_subject and created_at is not null) then
    return 'ok';
  end if;
  -- The same rule as needsSetup() in the app.
  if p_kind = 'person' and not exists (
    select 1 from public.profiles p join auth.users u on u.id = p.id
    where p.id::text = p_subject
      and trim(coalesce(p.country, '')) <> '' and trim(coalesce(p.phone, '')) <> ''
      and u.email_confirmed_at is not null
      and (u.banned_until is null or u.banned_until < now())
  ) then
    return 'setup';
  end if;

  -- A second try by the same person takes no second place.
  delete from public.wallet_places where kind = p_kind and subject = p_subject;
  select * into limits from public.wallet_limits;
  if public.wallets_used() >= coalesce(limits.total, 0) then
    return 'full';
  end if;
  if p_kind = 'person' and public.wallets_for_people_today() >= limits.people_per_day then
    return 'today';
  end if;
  insert into public.wallet_places (kind, subject) values (p_kind, p_subject);
  return 'ok';
end;
$$;

-- What happened: made, or certainly not made (the place is given back).
create function public.settle_wallet_place(p_kind text, p_subject text, p_created boolean)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if p_created then
    insert into public.wallet_places (kind, subject, created_at) values (p_kind, p_subject, now())
    on conflict (kind, subject) do update set created_at = coalesce(wallet_places.created_at, now());
  else
    delete from public.wallet_places where kind = p_kind and subject = p_subject and created_at is null;
  end if;
end;
$$;

create function public.check_wallet_places()
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  limits public.wallet_limits;
  free integer;
begin
  select * into limits from public.wallet_limits;
  free := limits.total - public.wallets_used();
  if free <= 0 then
    perform public.open_alert('wallets_full', '', 'No wallets left',
      'All ' || limits.total || ' wallets in your wallet plan are used, so new people can''t get one. Upgrade the plan, then raise the limit.');
  else
    perform public.clear_alert('wallets_full');
    if free <= 2 then
      perform public.open_alert('wallets_low', '', 'Few wallets left',
        'Your wallet plan has room for ' || free || ' more out of ' || limits.total || '.');
    else
      perform public.clear_alert('wallets_low');
    end if;
  end if;

  -- Closes quietly: it only means a day has passed.
  if public.wallets_for_people_today() >= limits.people_per_day then
    perform public.open_alert('wallets_today', '', 'Today''s new wallets are used up',
      limits.people_per_day || ' people got a wallet in the last 24 hours, so others must wait. If you didn''t just invite people, the accounts may be fake.');
  else
    update public.system_alerts set resolved_at = now()
    where kind = 'wallets_today' and resolved_at is null;
  end if;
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
  perform public.check_wallet_places();
end;
$$;

revoke all on function public.wallets_used(), public.wallets_for_people_today(),
  public.reserve_wallet_place(text, text), public.settle_wallet_place(text, text, boolean), public.check_wallet_places()
  from public, anon, authenticated, service_role;
grant execute on function public.reserve_wallet_place(text, text), public.settle_wallet_place(text, text, boolean)
  to service_role;

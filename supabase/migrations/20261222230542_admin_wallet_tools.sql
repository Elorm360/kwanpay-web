-- Admin wallet tools: find a wallet, put it on hold and release it, and
-- check the books every night.
--
-- A hold stops money going out of a wallet. Money can still arrive, and
-- anything already under way still settles. Money leaves by two routes:
--   * KwanPay balances (send, withdraw, convert, pay): every one inserts a
--     row in public.transactions first, so one trigger covers them all.
--   * Blockchain payments: the money moves before the row is written, so the
--     hold is checked when the payer claims the request (below), and in the
--     dfns-wallet function for older direct payments.

-- ── Holds, and who did what ──────────────────────────────
create table public.wallet_holds (
  wallet_id uuid primary key references public.wallets (id) on delete cascade,
  reason text not null check (length(trim(reason)) between 5 and 500),
  placed_by uuid references public.admin_users (id) on delete set null,
  placed_at timestamptz not null default now()
);
comment on table public.wallet_holds is
  'Wallets that cannot send money out right now. A released hold leaves this table; its history stays in wallet_admin_events.';

-- No foreign keys: the record must outlive the wallet and the admin.
create table public.wallet_admin_events (
  id bigint generated always as identity primary key,
  wallet_id uuid not null,
  admin_id uuid not null,
  admin_name text not null,
  action text not null check (action in ('hold', 'release')),
  reason text not null,
  created_at timestamptz not null default now()
);
create index wallet_admin_events_wallet_idx on public.wallet_admin_events (wallet_id, id desc);
comment on table public.wallet_admin_events is
  'Permanent record of admin actions on wallets. Rows cannot be changed or removed.';

create function public.wallet_admin_events_locked()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  raise exception 'The admin record cannot be changed';
end;
$$;
create trigger wallet_admin_events_append_only
  before update or delete on public.wallet_admin_events
  for each row execute function public.wallet_admin_events_locked();
create trigger wallet_admin_events_no_truncate
  before truncate on public.wallet_admin_events
  for each statement execute function public.wallet_admin_events_locked();

-- ── Results of checking the books ────────────────────────
create table public.ledger_checks (
  id bigint generated always as identity primary key,
  checked_at timestamptz not null default now(),
  checked_by uuid references public.admin_users (id) on delete set null,
  problem_count integer not null,
  problems jsonb not null default '[]'::jsonb
);
create index ledger_checks_latest_idx on public.ledger_checks (checked_at desc);
comment on table public.ledger_checks is
  'Each run of ledger_verify(): nightly, or by an admin (checked_by). At most 100 problems are kept per run; problem_count is the full number.';

-- Admins read these through the website's server only.
alter table public.wallet_holds enable row level security;
alter table public.wallet_admin_events enable row level security;
alter table public.ledger_checks enable row level security;
revoke all on public.wallet_holds, public.wallet_admin_events, public.ledger_checks
  from public, anon, authenticated, service_role;
grant select on public.wallet_holds, public.wallet_admin_events, public.ledger_checks
  to service_role;

-- ── Enforcing a hold ─────────────────────────────────────
create function public.wallet_is_held(p_wallet_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (select 1 from public.wallet_holds where wallet_id = p_wallet_id);
$$;

create function public.enforce_wallet_hold()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.type not in ('Send', 'Payment', 'Withdrawal', 'Convert Out', 'Exchange')
    or new.status not in ('Pending', 'Completed') then
    return new;
  end if;
  -- A completed blockchain payment has already happened. Refusing the row
  -- would only hide it; it was stopped, or not, when it was claimed.
  if new.provider is not distinct from 'stellar_testnet' and new.status = 'Completed' then
    return new;
  end if;
  if public.wallet_is_held(new.wallet_id) then
    raise exception 'Your wallet is on hold, so you can''t send or pay right now. Contact KwanPay for help.'
      using errcode = 'P0001', hint = 'wallet_on_hold';
  end if;
  return new;
end;
$$;

create trigger transactions_wallet_hold
  before insert on public.transactions
  for each row execute function public.enforce_wallet_hold();

-- Same function as before, plus the hold check.
create or replace function public.claim_payment_request(
  p_reference text,
  p_payer uuid,
  p_lease_seconds integer default 120
)
returns public.payment_requests
language plpgsql
security definer
set search_path to ''
as $function$
declare
  request public.payment_requests;
begin
  if p_payer is null then
    raise exception 'A payer is required';
  end if;

  select * into request from public.payment_requests
  where reference = upper(trim(p_reference))
  for update;

  if not found then
    raise exception 'Payment request not found';
  end if;
  if request.status = 'paid' then
    raise exception 'This request has already been paid';
  end if;
  if request.status <> 'open' then
    raise exception 'This request was cancelled';
  end if;
  if request.expires_at <= now() then
    raise exception 'This request has expired';
  end if;
  if public.wallet_is_held(p_payer) then
    raise exception 'Your wallet is on hold, so you can''t send or pay right now. Contact KwanPay for help.'
      using errcode = 'P0001', hint = 'wallet_on_hold';
  end if;
  if request.paying_until is not null
     and request.paying_until > now()
     and request.paying_by is distinct from p_payer then
    raise exception 'Someone is already paying this request. Try again in a moment.';
  end if;

  update public.payment_requests
  set paying_by = p_payer,
      paying_until = now() + make_interval(secs => greatest(30, least(p_lease_seconds, 600)))
  where id = request.id
  returning * into request;

  return request;
end;
$function$;

-- ── Placing and releasing a hold ─────────────────────────
-- Operators can place one, so a problem is stopped quickly. Releasing lets
-- money move again, so it takes an admin or owner.
create function public.admin_set_wallet_hold(
  p_admin_id uuid,
  p_wallet_id uuid,
  p_hold boolean,
  p_reason text
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  actor public.admin_users;
  why text := trim(coalesce(p_reason, ''));
begin
  select * into actor from public.admin_users where id = p_admin_id and is_active;
  if not found or actor.role not in ('operator', 'admin', 'owner') then
    raise exception 'You are not allowed to do this';
  end if;
  if p_hold is null then
    raise exception 'Choose hold or release';
  end if;
  if not p_hold and actor.role not in ('admin', 'owner') then
    raise exception 'Only an admin or owner can release a hold';
  end if;
  if length(why) not between 5 and 500 then
    raise exception 'Give a reason of 5 to 500 characters';
  end if;

  -- One action at a time on a wallet, so the record matches what happened.
  perform 1 from public.wallets where id = p_wallet_id for update;
  if not found then
    raise exception 'Wallet not found';
  end if;

  if p_hold then
    insert into public.wallet_holds (wallet_id, reason, placed_by)
    values (p_wallet_id, why, p_admin_id)
    on conflict (wallet_id) do nothing;
    if not found then
      raise exception 'This wallet is already on hold';
    end if;
  else
    delete from public.wallet_holds where wallet_id = p_wallet_id;
    if not found then
      raise exception 'This wallet is not on hold';
    end if;
  end if;

  insert into public.wallet_admin_events (wallet_id, admin_id, admin_name, action, reason)
  values (p_wallet_id, p_admin_id, actor.display_name, case when p_hold then 'hold' else 'release' end, why);
end;
$$;

-- ── Finding a wallet ─────────────────────────────────────
-- By name, email, wallet ID, blockchain address, or the reference or record
-- of a payment. With nothing typed: wallets on hold, then the newest.
create function public.admin_find_wallets(p_query text default '')
returns table (
  id uuid, wallet_id text, full_name text, email text,
  created_at timestamptz, on_hold boolean
)
language sql
stable
security definer
set search_path = ''
as $$
  with typed as (
    select trim(coalesce(p_query, '')) as q,
           '%' || replace(replace(replace(trim(coalesce(p_query, '')), '\', '\\'), '%', '\%'), '_', '\_') || '%' as part
  )
  select w.id, w.wallet_id, p.full_name, coalesce(p.email, u.email::text), w.created_at, h.wallet_id is not null
  from typed
  cross join public.wallets w
  left join public.profiles p on p.id = w.id
  left join auth.users u on u.id = w.id
  left join public.wallet_holds h on h.wallet_id = w.id
  where typed.q = ''
     or p.full_name ilike typed.part
     or p.email ilike typed.part
     or u.email ilike typed.part
     or w.wallet_id ilike typed.part
     or exists (select 1 from public.user_stellar_wallets s
                where s.user_id = w.id and s.address = upper(typed.q))
     or exists (select 1 from public.transactions t
                where t.wallet_id = w.id
                  and (t.reference = upper(typed.q) or t.provider_reference = lower(typed.q)))
  order by h.wallet_id is not null desc, w.created_at desc
  limit 25;
$$;

-- ── Checking the books ───────────────────────────────────
create function public.run_ledger_check(p_admin_id uuid default null)
returns public.ledger_checks
language plpgsql
security definer
set search_path = ''
as $$
declare
  result public.ledger_checks;
begin
  insert into public.ledger_checks (checked_by, problem_count, problems)
  select p_admin_id, count(*),
         coalesce(jsonb_agg(to_jsonb(v) - 'n') filter (where v.n <= 100), '[]'::jsonb)
  from (select *, row_number() over () as n from public.ledger_verify()) v
  returning * into result;
  return result;
end;
$$;

revoke all on function
  public.wallet_admin_events_locked(),
  public.wallet_is_held(uuid),
  public.enforce_wallet_hold(),
  public.claim_payment_request(text, uuid, integer),
  public.admin_set_wallet_hold(uuid, uuid, boolean, text),
  public.admin_find_wallets(text),
  public.run_ledger_check(uuid)
from public, anon, authenticated, service_role;
grant execute on function
  public.wallet_is_held(uuid),
  public.claim_payment_request(text, uuid, integer),
  public.admin_set_wallet_hold(uuid, uuid, boolean, text),
  public.admin_find_wallets(text),
  public.run_ledger_check(uuid)
to service_role;

select cron.schedule('nightly-ledger-check', '30 2 * * *', 'select public.run_ledger_check()');
-- A first result, so the admin pages have one from the start.
select public.run_ledger_check();

-- Launch hardening, from the audit.
--
-- 1. Rate limits shared by every server instance (the website's limits
--    lived in memory, so each serverless instance had its own count).
-- 2. Admin sessions can be revoked: signing out or resetting a password
--    ends every session issued before it.
-- 3. A daily cap on wallets opened at KwanPay's expense (sponsored
--    reserves), so mass sign-ups can't drain the sponsor account.
-- 4. Payments that reach a business for a code that was cancelled or had
--    expired are recorded, so the business can see and refund them.
-- 5. Indexes for foreign keys that had none.

-- 1. Rate limits ------------------------------------------------------

create table if not exists public.rate_limits (
  key text primary key,
  count integer not null default 0,
  reset_at timestamptz not null
);
alter table public.rate_limits enable row level security;
-- No policies: only the service role (which bypasses RLS) uses it.
comment on table public.rate_limits is
  'Fixed-window counters for website rate limits. Service role only.';

-- Counts one hit for p_key and reports whether it is over p_limit in the
-- current window. Expired windows restart at 1.
create or replace function public.rate_limit_hit(
  p_key text,
  p_limit integer,
  p_window_seconds integer
)
returns table (limited boolean, retry_after_seconds integer)
language plpgsql
security definer
set search_path to ''
as $function$
declare
  rec public.rate_limits;
begin
  insert into public.rate_limits as r (key, count, reset_at)
  values (p_key, 1, now() + make_interval(secs => p_window_seconds))
  on conflict (key) do update
    set count = case when r.reset_at <= now() then 1 else r.count + 1 end,
        reset_at = case when r.reset_at <= now()
                        then now() + make_interval(secs => p_window_seconds)
                        else r.reset_at end
  returning * into rec;

  -- Keep the table small: drop windows that ended a day ago.
  if random() < 0.01 then
    delete from public.rate_limits where reset_at < now() - interval '1 day';
  end if;

  return query select rec.count > p_limit,
    greatest(0, ceil(extract(epoch from rec.reset_at - now()))::integer);
end;
$function$;

-- Reports whether p_key has reached p_limit, without counting a hit.
create or replace function public.rate_limit_peek(p_key text, p_limit integer)
returns table (limited boolean, retry_after_seconds integer)
language sql
stable
security definer
set search_path to ''
as $function$
  select coalesce(bool_or(r.count >= p_limit and r.reset_at > now()), false),
         coalesce(max(greatest(0, ceil(extract(epoch from r.reset_at - now()))::integer))
                  filter (where r.reset_at > now()), 0)
  from public.rate_limits r
  where r.key = p_key;
$function$;

create or replace function public.rate_limit_clear(p_key text)
returns void
language sql
security definer
set search_path to ''
as $function$
  delete from public.rate_limits where key = p_key;
$function$;

revoke all on function public.rate_limit_hit(text, integer, integer) from public, anon, authenticated;
revoke all on function public.rate_limit_peek(text, integer) from public, anon, authenticated;
revoke all on function public.rate_limit_clear(text) from public, anon, authenticated;
grant execute on function public.rate_limit_hit(text, integer, integer) to service_role;
grant execute on function public.rate_limit_peek(text, integer) to service_role;
grant execute on function public.rate_limit_clear(text) to service_role;

-- 2. Admin session revocation -----------------------------------------

alter table public.admin_users
  add column if not exists sessions_valid_after timestamptz not null default '-infinity';
comment on column public.admin_users.sessions_valid_after is
  'Admin sessions issued before this time are rejected (sign-out, password reset).';

-- 3. Sponsored wallet cap ---------------------------------------------

create table if not exists public.sponsored_activations (
  id uuid primary key default gen_random_uuid(),
  kind text not null check (kind in ('user', 'business')),
  subject_id uuid not null,
  created_at timestamptz not null default now()
);
alter table public.sponsored_activations enable row level security;
create index if not exists sponsored_activations_created_at_idx
  on public.sponsored_activations (created_at);
comment on table public.sponsored_activations is
  'One row per wallet KwanPay pays to open on Stellar; counts against a daily cap. Service role only.';

-- Takes one of today's p_daily_cap sponsored openings, or returns null
-- when the cap is used up. A lock serialises callers so two can't both
-- take the last place.
create or replace function public.reserve_sponsored_activation(
  p_kind text,
  p_subject uuid,
  p_daily_cap integer
)
returns uuid
language plpgsql
security definer
set search_path to ''
as $function$
declare
  used integer;
  new_id uuid;
begin
  perform pg_advisory_xact_lock(hashtext('kwanpay.sponsored_activations'));
  select count(*) into used from public.sponsored_activations
  where created_at > now() - interval '24 hours';
  if used >= p_daily_cap then
    return null;
  end if;
  insert into public.sponsored_activations (kind, subject_id)
  values (p_kind, p_subject)
  returning sponsored_activations.id into new_id;
  return new_id;
end;
$function$;

-- Gives the place back when the opening failed before reaching Stellar.
create or replace function public.release_sponsored_activation(p_id uuid)
returns void
language sql
security definer
set search_path to ''
as $function$
  delete from public.sponsored_activations where id = p_id;
$function$;

revoke all on function public.reserve_sponsored_activation(text, uuid, integer) from public, anon, authenticated;
revoke all on function public.release_sponsored_activation(uuid) from public, anon, authenticated;
grant execute on function public.reserve_sponsored_activation(text, uuid, integer) to service_role;
grant execute on function public.release_sponsored_activation(uuid) to service_role;

-- 4. Payments to cancelled or expired codes ----------------------------

create table if not exists public.unmatched_payments (
  id uuid primary key default gen_random_uuid(),
  request_id uuid not null references public.payment_requests(id) on delete cascade,
  business_id uuid not null references public.businesses(id) on delete cascade,
  tx_hash text not null unique,
  from_address text not null,
  amount numeric(18, 2) not null,
  reason text not null check (reason in ('cancelled', 'expired')),
  received_at timestamptz not null,
  created_at timestamptz not null default now(),
  refunded_at timestamptz
);
create index if not exists unmatched_payments_request_id_idx on public.unmatched_payments (request_id);
create index if not exists unmatched_payments_business_id_idx on public.unmatched_payments (business_id);
alter table public.unmatched_payments enable row level security;
comment on table public.unmatched_payments is
  'Payments that reached a business for a code that was cancelled or had expired. Written by dfns-wallet check-request.';

create policy "Business owners see their unmatched payments"
  on public.unmatched_payments for select to authenticated
  using (exists (
    select 1 from public.businesses b
    where b.id = unmatched_payments.business_id and b.owner_id = (select auth.uid())
  ));

-- 5. Foreign key indexes ----------------------------------------------

create index if not exists businesses_reviewed_by_idx on public.businesses (reviewed_by);
create index if not exists kyc_submissions_target_tier_idx on public.kyc_submissions (target_tier);
create index if not exists kyc_submissions_reviewed_by_idx on public.kyc_submissions (reviewed_by);
create index if not exists lead_audit_events_actor_admin_id_idx on public.lead_audit_events (actor_admin_id);
create index if not exists leads_archived_by_admin_id_idx on public.leads (archived_by_admin_id);
create index if not exists member_deletion_events_actor_admin_id_idx on public.member_deletion_events (actor_admin_id);
create index if not exists payment_requests_paid_by_idx on public.payment_requests (paid_by);
create index if not exists user_kyc_tier_idx on public.user_kyc (tier);

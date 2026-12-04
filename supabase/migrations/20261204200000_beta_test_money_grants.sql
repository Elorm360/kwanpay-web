-- Private beta: each tester's wallet receives free test dollars once, so
-- nobody has to copy their address into a Stellar faucet website.
-- dfns-wallet writes here (service role); a row reserves the grant before
-- any test money moves, and the primary key makes it once per person.

create table if not exists public.beta_test_money_grants (
  user_id uuid primary key references auth.users(id) on delete cascade,
  amount numeric(18, 2) not null,
  tx_hash text,
  created_at timestamptz not null default now()
);

alter table public.beta_test_money_grants enable row level security;
-- No policies: only the service role (which bypasses RLS) uses it.

comment on table public.beta_test_money_grants is
  'One free test-dollar grant per tester (Stellar Testnet USDC, no real value). Written by dfns-wallet.';

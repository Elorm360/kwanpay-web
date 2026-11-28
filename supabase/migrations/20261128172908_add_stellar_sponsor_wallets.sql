-- Sponsored activation of user wallets (CAP-33), Instawards follow-on.
-- KwanPay's sponsor account pays the reserves that open each user's DFNS
-- wallet on Stellar and add its USDC trustline. The sponsor is itself a
-- DFNS wallet, so no Stellar secret key is stored anywhere. Service role only.

create table public.stellar_sponsor_wallets (
  network text primary key check (network in ('StellarTestnet', 'Stellar')),
  provider text not null default 'dfns' check (provider in ('dfns')),
  provider_wallet_id text not null unique,
  address text not null check (address ~ '^G[A-Z2-7]{55}$'),
  created_at timestamptz not null default now()
);

alter table public.stellar_sponsor_wallets enable row level security;
revoke all on public.stellar_sponsor_wallets from anon, authenticated;

alter table public.user_stellar_wallets
  add column activation_tx_hash text
    check (activation_tx_hash is null or activation_tx_hash ~ '^[a-f0-9]{64}$'),
  add column sponsored_by text
    check (sponsored_by is null or sponsored_by ~ '^G[A-Z2-7]{55}$');

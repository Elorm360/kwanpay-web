-- Recoverable Stellar wallets from DFNS (Instawards follow-on, Deliverable 1).
-- One provider-managed Testnet wallet per KwanPay user, replacing keys kept
-- on the phone. Written only by the dfns-wallet Edge Function (service role).

create table public.user_stellar_wallets (
  user_id uuid primary key references auth.users (id) on delete cascade,
  provider text not null default 'dfns' check (provider in ('dfns')),
  provider_wallet_id text not null unique,
  network text not null check (network in ('StellarTestnet', 'Stellar')),
  address text check (address is null or address ~ '^G[A-Z2-7]{55}$'),
  activated_at timestamptz,
  created_at timestamptz not null default now()
);

alter table public.user_stellar_wallets enable row level security;
create policy "Users can view their wallet" on public.user_stellar_wallets
  for select to authenticated using (user_id = (select auth.uid()));
revoke insert, update, delete on public.user_stellar_wallets from anon, authenticated;

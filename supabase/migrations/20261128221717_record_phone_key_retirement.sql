-- Retiring the Stellar keys earlier app versions kept on the phone.
-- The app closes the old phone account into the user's recoverable DFNS
-- wallet (pay USDC, remove trustline, account merge) and deletes the key;
-- dfns-wallet checks the merge on Horizon and records it here.

alter table public.user_stellar_wallets
  add column retired_phone_address text
    check (retired_phone_address is null or retired_phone_address ~ '^G[A-Z2-7]{55}$'),
  add column phone_retirement_tx_hash text
    check (phone_retirement_tx_hash is null or phone_retirement_tx_hash ~ '^[a-f0-9]{64}$'),
  add column phone_key_retired_at timestamptz;

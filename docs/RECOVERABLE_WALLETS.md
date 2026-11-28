# Recoverable wallets (DFNS) with sponsored activation

Status: working on Stellar Testnet since 28 Nov 2026. Instawards follow-on,
Deliverable 1; prepares the SCF Build Award Integration Track (DFNS is on the
SCF Integration List).

## Why

The first USDC flow kept each user's Stellar secret key on their phone. A lost
or reset phone meant a lost account. A recoverable wallet keeps the key with
DFNS (a wallet-infrastructure provider using MPC key shares), so the account
survives the device. KwanPay also pays the account's opening reserves, so a
traveler needs no XLM to start.

## How it works

```
App (Flutter)                Edge Function dfns-wallet          DFNS            Stellar
-------------                -------------------------          ----            -------
Create recoverable wallet -> ensure-wallet ----------------->  POST /wallets
                             saves user_stellar_wallets row
Open on Stellar ----------->  activate-wallet
                             builds the sponsored tx
                             asks DFNS to sign (sponsor) --->  POST /keys/{id}/signatures
                             asks DFNS to sign (user) ------>  POST /keys/{id}/signatures
                             verifies both signatures
                             submits --------------------------------------------> Horizon
                             saves activated_at, tx hash
```

The activation is one transaction (CAP-33 sponsored reserves):

| # | Operation | Source |
|---|---|---|
| 1 | `BeginSponsoringFutureReserves(user)` | KwanPay sponsor |
| 2 | `CreateAccount(user, 0 XLM)` | KwanPay sponsor |
| 3 | `ChangeTrust(USDC)` | user |
| 4 | `EndSponsoringFutureReserves` | user |

The sponsor pays the fee and all three reserves (two for the account, one for
the USDC trustline). Each account's reserves stay attributed to the KwanPay
sponsor onchain, which makes KwanPay's activated accounts countable from
Horizon alone.

Both accounts are DFNS wallets: KwanPay's sponsor is a DFNS wallet too, so no
Stellar secret key is stored in KwanPay's database, code or secrets. The
function checks each DFNS signature against the transaction hash before
adding it, because DFNS's documentation doesn't specify the returned format.

## Code

- `supabase/functions/_shared/dfns.ts`: DFNS client for Deno (user-action
  signing with Web Crypto, key signatures)
- `supabase/functions/_shared/stellar-activation.ts`: builds, signs and
  submits the sponsored transaction
- `supabase/functions/dfns-wallet/index.ts`: `health`, `ensure-wallet`,
  `setup-sponsor`, `activate-wallet`
- `supabase/migrations/20261128143927_add_user_stellar_wallets.sql`,
  `20261128172908_add_stellar_sponsor_wallets.sql`
- App: `lib/core/services/stellar/recoverable_wallet_service.dart` and the
  Recoverable wallet card in `usdc_pay_screen.dart`

## Evidence (Testnet)

First sponsored activation, from the app on a Samsung S26 Ultra:

- Transaction `488b98f0169f68be354a2c788306f2cd7e11d899d10ebc5988ad9a02a4284639`,
  ledger 5975663, 2026-11-28 21:39:20 UTC, 4 operations, 2 signatures, fee
  400 stroops paid by the sponsor:
  https://stellar.expert/explorer/testnet/tx/488b98f0169f68be354a2c788306f2cd7e11d899d10ebc5988ad9a02a4284639
- User account `GA5EFPABADKCAUSOEFFZDV7XEZBFKDAJGNPEE6OAZZIMJV2HR3HEFHOL`:
  0 XLM, USDC trustline, sponsor
  `GBFMYEGDDM7LBK2TVVMFILYKQBSBQJT6JWYTEXQAMJACYANWAMWPPNYZ`
  (KwanPay's sponsor), 3 sponsored reserves

## Known limits and next steps

- Payments still go from the phone-held account. Next: send USDC from the
  DFNS wallet (DFNS signs, KwanPay submits), then retire the phone key.
- Wallets are organisation-managed by KwanPay's DFNS service account. Before
  mainnet, move to delegated wallets so each user controls their own key.
- `setup-sponsor` can be called by any signed-in user but only ever creates
  one sponsor; restrict it to admins before mainnet.
- On mainnet the sponsor needs real XLM and a top-up alert; each activation
  locks 1.5 XLM of reserves (3 x 0.5 XLM) until the account is merged.
- The DFNS account is on a trial plan; confirm pricing before relying on it.

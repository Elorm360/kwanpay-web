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

First USDC payment from the DFNS wallet, from the app (Pay from:
Recoverable wallet), 2.50 Testnet USDC to the test business Airport Shuttle:

- Transaction `1f86454ef7cdb4f8fa31535736674ec97ecc79354eae36a4a305c7faae2a6a8a`,
  ledger 5976011, 2026-11-28 22:08:20 UTC, 2 signatures (both from DFNS).
  Source and fee account: the sponsor (fee 100 stroops). Payment from
  `GA5EFP…HEFHOL` to the business. Memo hash = SHA-256 of the KwanPay
  reference `KWP-TXN-HOLERMX2AT-1WCDEZA`:
  https://stellar.expert/explorer/testnet/tx/1f86454ef7cdb4f8fa31535736674ec97ecc79354eae36a4a305c7faae2a6a8a
- `verify-stellar-usdc-payment` confirmed it on Horizon and the KwanPay
  record moved to Completed. The wallet went from 20.00 to 17.50 USDC and
  still holds 0 XLM.

## Who gets a wallet

The DFNS plan allows a fixed number of wallets, so `createWallet` in
`dfns-wallet` is the only place that makes one, and it asks
`reserve_wallet_place()` first. A person gets one only when:

- their email is confirmed and their country and phone number are saved
- fewer than `people_per_day` people got one in the last 24 hours (2)
- the plan has room: `total` (10) counts people, businesses, the demo café
  and the sponsor

Approved businesses skip the daily limit. The app asks for a wallet when it
is first needed (test money, receiving, asking, paying or sending), not at
sign-up. Admins are alerted at two left, at none, and when a day's places
are used.

After upgrading the plan, or before inviting a group:

```sql
update public.wallet_limits set total = 100, people_per_day = 20;
```

Deleting an account doesn't delete its wallet at DFNS, so its row in
`wallet_places` stays and still counts.

## Payments

`dfns-wallet` `pay-usdc` takes only a KwanPay payment reference. It loads the
pending payment for the signed-in user and pays exactly its amount to exactly
its business, so the client cannot change either. The sponsor is the
transaction source and pays the fee (the user's account holds no XLM); the
payment operation's source is the user's account. Before sending, it looks
for an earlier transaction with the same memo, so a retry after a lost answer
never pays twice. The app then calls `verify-stellar-usdc-payment`, which
checks the payment on Horizon independently (memo, sender, destination,
amount) before marking it paid.

## Retiring the phone key

Earlier versions of the app created a Stellar account per user and kept its
secret key on the phone. The app no longer creates these keys or funds new
phone accounts; the recoverable wallet is the only way to pay.

A phone that still holds an old key shows an "Old phone account" card with
one action. It submits one transaction, signed by the phone key for the
last time:

| # | Operation | Effect |
|---|---|---|
| 1 | `Payment` (whole USDC balance, exact string) | USDC moves to the recoverable wallet |
| 2 | `ChangeTrust(USDC, limit 0)` | removes the trustline so the account can close |
| 3 | `AccountMerge` | closes the account; its XLM goes to the recoverable wallet |

Stellar applies all three or none. Only after Stellar accepts it does the
app delete the key from secure storage. `dfns-wallet`
`record-phone-retirement` then checks on Horizon that the transaction merged
the phone address on record into this user's DFNS address and that the
phone account no longer exists, and stores the address, hash and time on
`user_stellar_wallets`. If a phone still has a key for an account that no
longer exists, the app deletes it on sight, since it controls nothing.

Evidence (Testnet): transaction
`16439db28c4cc018cb0f0262115104fb013dac28bdb60d3c0a354298ec108378`, ledger
5976213, 2026-11-28 22:25:10 UTC, memo "KwanPay: retire phone key":
https://stellar.expert/explorer/testnet/tx/16439db28c4cc018cb0f0262115104fb013dac28bdb60d3c0a354298ec108378
Before: phone account `GAWULG…G6IOKV` 32.50 USDC and 9,999.99997 XLM;
recoverable wallet 17.50 USDC, 0 XLM. After: the phone account returns 404
on Horizon; the recoverable wallet holds 50.00 USDC and 9,999.99994 XLM,
with its reserves still sponsored by KwanPay.

## Known limits and next steps

- Every payment and activation uses the sponsor's sequence number, so
  simultaneous ones can fail with `tx_bad_seq` and need a retry. Before
  scale: fee-bump transactions (if DFNS signs them) or channel accounts.
- Wallets are organisation-managed by KwanPay's DFNS service account. Before
  mainnet, move to delegated wallets so each user controls their own key.
- `setup-sponsor` can be called by any signed-in user but only ever creates
  one sponsor; restrict it to admins before mainnet.
- On mainnet the sponsor needs real XLM and a top-up alert; each activation
  locks 1.5 XLM of reserves (3 x 0.5 XLM) until the account is merged.
- The DFNS account is on a trial plan; confirm pricing before relying on it.

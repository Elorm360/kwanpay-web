# Merchant payments: design

How tourism businesses join KwanPay and ask travelers for payment on Stellar.
Part of the Instawards follow-on sprint (Deliverable 2). Testnet only.

Status: working end to end on Testnet since 28 Nov 2026. See
[Built](#built) and [Evidence](#evidence-testnet) at the end.

## Goals

- A business signs up on the KwanPay website, is approved by KwanPay, and
  gets a Stellar account that can receive USDC.
- The business creates a payment request (amount, what it is for, booking
  reference) and shows it as a QR code or link.
- A traveler scans it in the KwanPay app and pays in USDC.
- KwanPay verifies the payment on Stellar and the business sees it on its
  dashboard.
- Nothing about the design is specific to Ghana: country, currency and
  asset are data, so new markets need configuration, not code.

## Data model

### `businesses`

One row per business. A business is owned by one KwanPay user account
(the person who registered it).

| Column | Notes |
|---|---|
| `id` | UUID |
| `owner_id` | The user who registered it. One business per owner for now. |
| `display_name`, `legal_name` | Shown to travelers / used for review |
| `category` | `accommodation`, `transport`, `tours`, `experiences`, `food`, `other` |
| `country` | ISO 3166-1 alpha-2, e.g. `GH`. Not limited to Ghana. |
| `city`, `contact_email`, `contact_phone`, `website` | For review and receipts |
| `status` | `pending` → `approved` / `rejected`; `approved` → `suspended` |
| `review_note`, `reviewed_by`, `reviewed_at` | Set by the admin review |
| `stellar_receiving_key` | Public key (G…) that receives payments. Unique. |
| `receiving_key_source` | `provided` (business brings its own) or `kwanpay` (created and sponsored by KwanPay in week 2) |

Only approved businesses with a receiving key can create payment requests.

### `payment_requests`

| Column | Notes |
|---|---|
| `id` | UUID |
| `business_id` | The business asking for payment |
| `reference` | `KWP-REQ-…`, unique; the thread through everything |
| `amount`, `asset_code`, `asset_issuer` | e.g. `12.50 USDC` from Circle's Testnet issuer |
| `description`, `booking_reference` | What the payment is for |
| `memo_hash` | SHA-256 of `reference`, base64 (what goes on chain) |
| `sep7_uri` | The SEP-7 URI encoded in the QR code |
| `status` | `open` → `paid`; `open` → `cancelled`; open requests past `expires_at` read as `expired` |
| `expires_at` | Default 30 minutes; at most 7 days |
| `paid_tx_hash`, `paid_by`, `paid_at` | Set when verified |

### `trips`

A trip is what a business sells to one customer or group: a name, 1 to 12
priced items, an optional deposit, and a random 10-character code. Its link,
`https://www.kwanpay.app/t/<code>`, opens the app on Android phones that have
it (`/.well-known/assetlinks.json`) and a web page everywhere else.

- **KwanPay never holds trip money.** The deposit and the balance are ordinary
  payment requests (`payment_requests.trip_id`, `trip_part`), made by
  `trip_payment_code` when someone goes to pay. Each part has one live code,
  so it can't be paid twice, and the next part opens once the first is paid.
- The database adds up the total. The phone never sends one.
- The link is the permission: whoever has it can see and pay the trip.
  Opening it in the app keeps it in that person's Trips (`trip_guests`). Who
  the trip is for is shown only to the business.
- Cancelling closes the codes and tells everyone who opened it. The business
  returns anything already paid.
- All reads and changes go through functions: `create_trip`, `open_trip`,
  `my_trips`, `cancel_trip`, `trip_payment_code`, and `public_trip` (website
  server only).

## SEP-7 payment request

Payment requests use the standard Stellar payment URI
([SEP-7](https://github.com/stellar/stellar-protocol/blob/master/ecosystem/sep-0007.md)),
so any SEP-7 wallet can read them, not just KwanPay:

```
web+stellar:pay
  ?destination=<business receiving key>
  &amount=12.50
  &asset_code=USDC
  &asset_issuer=<Circle Testnet USDC issuer>
  &memo=<base64 SHA-256 of the reference>
  &memo_type=MEMO_HASH
  &msg=<description, URL-encoded, at most 300 characters>
```

- The memo is a hash memo of the request reference, the same scheme the
  sprint 1 verifier already checks, so one payment maps to one request.
- `origin_domain` and `signature` are left out until KwanPay publishes a
  `stellar.toml` with a URI signing key on its own domain. SEP-7 says a
  wallet must not show `origin_domain` unless the signature checks.
- The KwanPay app reads the `reference` through the API (it is not in the
  URI), shows the business name and amount, and pays.

## Flow

```
Business (web)                KwanPay backend                  Traveler (app)          Stellar
──────────────                ───────────────                  ──────────────          ───────
register_business ──────────▶ businesses (pending)
                              admin approves ─▶ approved
create_payment_request ─────▶ payment_requests (open)
show QR (sep7_uri) ─────────────────────────────────────────▶ scan QR
                              get_payment_request ◀────────── look up by memo
                              (business name, amount, status)
                                                               sign + submit ─────────▶ USDC payment
                                                                                        memo = hash
                              verify on Horizon ◀───────────── verify
                              payment_requests (paid) ───────▶ business dashboard
```

Verification (week 3) reuses the sprint 1 checks: successful, hash memo
equals the request's `memo_hash`, Circle USDC, destination equals the
business receiving key, amount matches, and the payer is a KwanPay wallet.

## Access rules

- Business owners read and manage only their own business and requests.
- Travelers never read the tables directly: they look up one open request
  through a function that returns only what a payer needs.
- Approval, rejection and suspension happen only through the admin site
  (server-side, with the reviewing admin recorded).
- Requests cannot be edited after creation; a mistake is cancelled and a new
  request is created, so the QR a traveler scanned always matches the record.

## Out of scope this sprint

Document uploads for business verification (KYB), settlement to Mobile
Money or bank accounts, refunds, and signed SEP-7 URIs.

## Built

| Piece | Where |
|---|---|
| Business sign-in, registration, status, receiving setup, payment requests with QR, live status, recent requests | Website `/business/portal` (`components/business/*`) |
| Approve, reject (with reason), suspend, restore | Website `/admin/businesses` (operators and up) |
| Receiving account: the owner's own wallet, opened first if they have none. Each payment is also written in the owner's activity | `dfns-wallet` `ensure-business-wallet` and `use_owner_wallet`, run by the owner's session once approved |
| Scan a QR or type a `KWP-REQ-` code, see business and amount, pay | App: Home, Send, "Scan to pay" |
| Pay from the traveler's DFNS wallet, verify on Horizon, mark paid | `dfns-wallet` `pay-request` and `mark_payment_request_paid` (service role only) |
| Detect a payment from any Stellar wallet (KwanPay or not) | `dfns-wallet` `check-request`, called by the portal every 5 seconds while a request is open; `payment-worker` does the same in the background every minute |
| Tell people when money moves | Triggers write `notifications`; `payment-worker` sends them to phones through Firebase; the app lists them under the bell |
| Request payments in the traveler's Activity and receipts | `mark_payment_request_paid` writes a completed USDC Payment to `transactions` when the payer is a KwanPay user |

Decisions made while building:

- Businesses had a wallet of their own until 31 December 2026. Owners
  couldn't spend from it, so payments now land in the owner's wallet. A
  business with staff may want its money kept apart later. The demo café
  still has a separate wallet, and so does a business that brought its own.
- The receiving wallet is created from the business owner's own session,
  not by the admin site, so no service key is sent between servers. It runs
  only once the database shows the business approved.
- `pay-request` takes only the request code. Amount, destination and memo
  come from the request record; the destination must still equal the
  business's receiving key, and the request must be open and unexpired.
  Before sending it looks for an earlier transaction with the request's memo,
  so a retry never pays twice. It then verifies the payment on Horizon
  (success, memo, Circle USDC, sender, destination, amount) before calling
  `mark_payment_request_paid`.
- The KwanPay app reads the request by the memo in the SEP-7 URI, so the QR
  stays a standard Stellar payment URI any SEP-7 wallet can read.
- `check-request` (business owner only) looks through the business
  account's recent transactions for a successful one with the request's
  hash memo, then verifies it on Horizon: Circle USDC, the request amount,
  to the business account, sent before the request expired (a payment
  noticed late still counts if it was made in time). It records the sending
  account in `paid_from`. If that account is a KwanPay user's wallet,
  `paid_by` is set and the payment lands in their Activity; otherwise
  `paid_by` stays empty and no KwanPay transaction is written.
- A paid request's Activity row uses the request reference (`KWP-REQ-…`) and
  the Stellar hash as `provider_reference`, the same shape as other Testnet
  USDC payments, so the existing receipt and Stellar link work unchanged.

Known limits: with the portal closed, a payment is noticed by the background
check within about a minute (about five for codes over an hour old); a
business owner and a traveler can be the same KwanPay account; no KYB
documents yet.

## Evidence (Testnet)

28 Nov 2026, using the website portal and the app on a phone:

1. Business "Enono's Eatery" (food, Accra, GH) registered in the portal and
   approved in `/admin/businesses`.
2. Receiving wallet `GBINMOAXTZTREXCRIKKBHFW757Q5IDMEPDUDXK5BRECBJIHKFB2LB34B`:
   USDC trustline, 3 reserves sponsored by KwanPay's sponsor
   `GBFMYE…PNYZ`, 0 XLM.
3. Request `KWP-REQ-44CEECAEDD93C4BE` for 5.00 USDC shown as a QR code.
4. Paid from the app: transaction
   `fdffd419ec8c52e849692019d81c5c149a7af18baf37b08f3aa596d8a74593de`,
   ledger 5976943, 2026-11-28 23:26:00 UTC, 2 signatures (both from DFNS),
   fee 100 stroops paid by the sponsor, 5 USDC from the traveler's DFNS
   wallet `GA5EFP…HEFHOL` to the business. The memo on chain equals the
   request's `memo_hash`.
   https://stellar.expert/explorer/testnet/tx/fdffd419ec8c52e849692019d81c5c149a7af18baf37b08f3aa596d8a74593de
5. The request moved to `paid` (paid_at 23:26:01 UTC) and the portal showed
   "Paid, confirmed on the Stellar network". After the Activity change it
   also appears in the traveler's transactions as a completed 5.00 USDC
   Payment with the Stellar hash (backfilled by migration
   `20261128234423`).

Paid from a wallet that is not KwanPay's, same day:

6. Request `KWP-REQ-622D07E803244DDA` for 2.00 USDC ("Test from an outside
   Stellar wallet") shown as a QR code in the portal.
7. A plain Stellar Testnet account outside KwanPay,
   `GCN2JCNGUZFCXK4GMZVVMAA4JHFW7GASVV3CJHXBGTDMG6GX6T33V652`, paid the SEP-7
   URI with its own key: transaction
   `14e94834ae770b7472b695fe65a5205ec5f737fafc9deeff4a34e70fa27c79a7`,
   ledger 5977267, 2026-11-28 23:53:00 UTC, 1 signature, 2 USDC to the
   business, memo equal to the request's `memo_hash`.
   https://stellar.expert/explorer/testnet/tx/14e94834ae770b7472b695fe65a5205ec5f737fafc9deeff4a34e70fa27c79a7
8. With the request open, the portal's `check-request` found it and marked
   the request `paid` at 23:53:03 UTC (`paid_from` = `GCN2JC…V652`,
   `paid_by` empty, no KwanPay transaction written). The portal showed
   "Paid, confirmed on the Stellar network" without anyone touching it. The
   business account then held 7.00 USDC.

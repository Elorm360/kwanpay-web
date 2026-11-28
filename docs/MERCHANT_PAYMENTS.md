# Merchant payments: design

How tourism businesses join KwanPay and ask travelers for payment on Stellar.
Part of the Instawards follow-on sprint (Deliverable 2). Testnet only.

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

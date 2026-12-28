# KwanPay threat model (draft)

STRIDE threat model for KwanPay on Stellar Testnet, following the four
questions in Stellar's threat modeling guide
(<https://developers.stellar.org/docs/build/security-docs/threat-modeling>).
Draft for the Instawards follow-on sprint (Deliverable 3); updated as the
wallet provider and merchant payments land.

Status keys: **In place** (built and tested), **Planned** (in this sprint),
**Gap** (known, not yet addressed).

## 1. What are we working on?

### Components

| Component | What it is |
|---|---|
| Mobile app | Flutter (Android). Signs in with Supabase Auth; pays in Testnet USDC; scans SEP-7 QR codes. |
| Website and admin | Next.js on Vercel. Public site, business sign-up (planned), and the admin site (leads, KYC review, business review). |
| Database | Supabase Postgres: profiles, wallets, double-entry ledger, transactions, KYC, businesses, payment requests. Row-level security on every table. |
| Edge Functions | Deno functions, notably `verify-stellar-usdc-payment`, which checks payments on Horizon. |
| Stellar Testnet | Horizon API, Circle Testnet USDC, Friendbot. |
| Wallet provider (planned) | DFNS server-side wallets with fee sponsorship, replacing keys stored on the phone. |

### Assets

- User accounts and sessions; KYC documents (ID photos, selfies).
- Stellar signing keys (today on the phone; planned in DFNS).
- Payment records and the ledger; business receiving accounts.
- Admin sessions and the Supabase service-role key.
- The fee-sponsor account balance (planned).

### Trust boundaries

1. Phone ↔ Supabase (public internet; user JWT).
2. Browser ↔ website/admin (public internet; admin session cookie).
3. Website server and Edge Functions ↔ database (service role).
4. Backend ↔ Horizon (public Testnet API).
5. Backend ↔ wallet provider (planned; API credentials).
6. Payer ↔ printed or displayed QR code (physical world).

### Main flow: paying a business

1. A business creates a payment request; the database builds a SEP-7 URI whose memo is the SHA-256 of a unique `KWP-REQ-…` reference.
2. The traveler scans the QR; the app looks the request up by memo and shows the business name and amount.
3. The app signs and submits a USDC payment with that memo.
4. The backend verifies on Horizon (success, memo, issuer, sender, destination, amount) and marks the request paid.

## 2. What can go wrong? (STRIDE)

### Spoofing

| Threat | Mitigation | Status |
|---|---|---|
| Someone signs in as another user | Supabase Auth with email verification codes; password reset by code; rate-limited auth emails | In place |
| Someone poses as a KwanPay admin | Admin session is an HMAC-signed cookie checked against an active `admin_users` row on every request; login rate-limited per IP and account; password reset only for active admins, by code | In place |
| Admin account takeover through a weak or leaked password | Two-step sign-in for every admin: a password alone never gives a session, code tries are limited per account, a password alone cannot change the method, and resets alert admins' phones (`docs/ADMIN_SIGN_IN.md`) | In place. **Gap**: leaked-password protection not enabled; an admin who chooses codes by email is only as safe as that inbox, which can also reset the password |
| A fake QR code points travelers to an attacker's account | The app resolves the request by memo through KwanPay and pays only the destination stored for that approved business, not whatever the QR says; mismatches are refused | Planned |
| A fake business registers to receive payments | Businesses start `pending`; only an active admin can approve; suspension available | In place |
| Phishing SEP-7 links using KwanPay's name | Signed SEP-7 URIs (`origin_domain` + signature from KwanPay's `stellar.toml`) | **Gap**: needs a KwanPay domain and signing key |

### Tampering

| Threat | Mitigation | Status |
|---|---|---|
| A user edits balances, payments or KYC tier directly | Clients cannot insert, update or delete money, KYC or business tables; all changes go through functions that check the caller; ledger entries are append-only and journals must balance | In place |
| A balance drifts from the ledger, by a fault or by tampering | `ledger_verify()` runs every night and the result is stored; every admin page warns if it finds a problem or stops running | In place. It also alerts admins' phones and fails the outside checks, which email |
| A payment request is altered after the traveler scans it | Requests cannot be edited; mistakes are cancelled and replaced | In place |
| A payment is marked paid without a matching on-chain payment | Verification on Horizon checks success, hash memo, Circle issuer, sender, destination and amount before confirming | In place (sprint 1 flow); Planned for requests |
| Hidden code injected into build config (as in the earlier `postcss.config.mjs` incident) | CI guard scans config files for long lines, hidden whitespace payloads and dynamic-code primitives; secrets scan (gitleaks); main branch protection | In place |

### Repudiation

| Threat | Mitigation | Status |
|---|---|---|
| A user disputes a payment | Each payment has a KwanPay reference bound to an on-chain transaction by its memo; receipts show both | In place |
| An admin denies approving KYC or a business | `reviewed_by` and `reviewed_at` recorded on every decision; lead changes written to an audit table | In place |
| An admin denies putting a wallet on hold or releasing it | `wallet_admin_events` records who, when and why in the same step as the change; rows cannot be edited or deleted, even by the server | In place |
| No record of who changed system settings | Supabase dashboard actions are not audited by KwanPay | **Gap** |

### Information disclosure

| Threat | Mitigation | Status |
|---|---|---|
| One user reads another's data | Row-level security on every table, tested with two users (zero rows visible to the other user) | In place |
| KYC photos leak | Private storage bucket; users can only upload and read their own files; admins see photos through links that expire after 5 minutes | In place |
| A payer learns more about a business than needed | Payers read a request only through a function that returns the fields needed to pay | In place |
| Service-role key or other secrets leak | Server-only environment variables; secrets scan in CI | In place. **Gap**: secrets must be rotated from a clean device after the earlier malware incident |
| Stellar secret key leaks from the phone | Stored in Android encrypted storage today; moving to DFNS | Planned |

### Denial of service

| Threat | Mitigation | Status |
|---|---|---|
| Spam sign-ups or auth emails | Supabase rate limits on auth emails | In place |
| A business floods the system with payment requests | Requests expire (5 minutes to 7 days) | In place. **Gap**: per-business rate limit |
| Horizon is slow or down | Verification can be retried; payments stay Pending, never marked paid without proof | In place |
| The fee-sponsor account is drained by abuse | Sponsorship only for verified KwanPay users and approved actions, with a daily cap; an alert when the balance runs low (`docs/ALERTS.md`) | In place |

### Elevation of privilege

| Threat | Mitigation | Status |
|---|---|---|
| A user calls an admin function | Admin functions are executable only by the service role and re-check the admin's role | In place |
| A `SECURITY DEFINER` function is abused through a malicious `search_path` | Every such function pins `search_path = ''` and uses schema-qualified names | In place |
| A business owner acts on another business's requests | Ownership checked inside every function (tested) | In place |
| Wallet limits are bypassed | Limits enforced by a database trigger on every outgoing transaction | In place |
| A stolen or suspicious wallet keeps paying | An operator can put it on hold with a reason: a trigger refuses every outgoing transaction, and on-chain payments are checked before they are sent; only an admin or owner can release it | In place |
| Old code paths are abused | The retired payment-gateway Edge Functions (Fiatsend, Fincra, Flutterwave, Moolre) are removed from the code and database but **still deployed** in Supabase | **Gap**: delete them and their secrets in the Supabase dashboard |

### Sending to a KwanPay tag

| Threat | Protection | Left over |
| --- | --- | --- |
| A tag that looks like KwanPay or its staff | Reserved words are refused, also with digits for letters; `lily_28` and `lily28` can't both exist | Tags that resemble another person's. The sender sees the full name before sending |
| Money meant for an old tag reaches someone new | Tags given up, or left by a deleted account, are never reusable | None known |
| Paying twice after a lost answer | One reference per payment, recorded before money moves; a retry inside 6 minutes only looks (a network payment expires after 5); one send at a time per person | None known |
| Saying "arrived" when it didn't | Marked sent only after the network payment is checked: memo, sender, receiver, asset, amount | None known |
| Collecting names through tag search | Signed-in only, exact tag only, 60 searches per 10 minutes each | A patient person can still look up names of tags they can guess |
| Harassment through requests | 3 open per pair, 3 declines a day, 20 a day in total; notes are plain text | No way to block a person yet |
| Draining the account that pays network fees | 30 sends per 10 minutes each | Many accounts together; the sponsor balance alert covers this |

## 3. What are we going to do about it?

Before the pilot (this sprint):

1. Pay only the stored business destination after resolving a request by memo; refuse mismatched QR codes.
2. Move signing keys to DFNS with fee sponsorship limited to verified users and approved operations, plus sponsor balance alerts.
3. Monitoring and alerts: failed verifications, payments pending too long, sponsor balance, unusual request volume (see the monitoring plan).
4. Enable Supabase leaked-password protection, rotate secrets from a clean device, and delete the retired gateway Edge Functions and their secrets.

Before any mainnet use:

5. Per-business request rate limits; signed SEP-7 URIs from a KwanPay domain.
6. Independent security review or penetration test.

## 4. Did we do a good job?

Checked so far:

- Database rules tested in rolled-back transactions: KYC limits, the Stellar payment flow (start, retry, confirm, repeat confirm), business review and payment requests (18 checks, including row-level security between two users).
- Two real Testnet payments verified independently on Horizon and Stellar Expert, with the memo recomputed and matched.
- Supabase security advisor: no table without row-level security; remaining warnings are intended user-callable functions.

Review this model whenever a new component is added (wallet provider, ramps, mainnet) and after any incident.

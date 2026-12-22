# Payment notifications

People are told when money moves: under the bell in the app, and on their
phone even when the app is closed.

| Who | When | Says |
|---|---|---|
| Payer | A payment completes | "Payment made" |
| Business owner | A payment request is paid | "You received USD 1.50" |
| Business owner | Money arrives for a cancelled or expired code | "A payment needs your attention" |
| Receiver | Another KwanPay user sends money | "You received GH₵ 20.00" |

## How it works

1. Triggers on `transactions`, `payment_requests` and `unmatched_payments`
   write a row to `notifications` in the same database transaction as the
   money. A trigger that fails only logs a warning; it never blocks money.
2. That insert calls the `payment-worker` Edge Function (through `pg_net`,
   after commit), which sends the row to the person's phones with Firebase
   Cloud Messaging.
3. `pg_cron` runs `payment_worker_tick()` every minute. It calls the worker
   only when there are payment requests to check or messages to retry. The
   worker then looks on Stellar for payments to open requests, so a payment
   is recorded with nobody watching the code.

Phones are addressed by Firebase installation ID (`device_tokens.token`). A
phone belongs to whoever signed in on it last and is removed at sign-out.
Messages are marked private, so a phone set to hide sensitive content hides
the amount on the lock screen. A message not sent within an hour stays in
the app only.

## Set-up, once per environment

1. Run the migration, then deploy `payment-worker` with JWT verification
   **off**: it checks the `x-worker-secret` header itself. The migration
   makes that secret and keeps it in Vault.
2. Store the project address in Vault (SQL editor):
   `select vault.create_secret('https://<project>.supabase.co', 'project_url');`
3. In Supabase, Edge Functions, Secrets: add `FIREBASE_SERVICE_ACCOUNT` with
   the JSON key of a Google service account that may send messages (role
   "Firebase Cloud Messaging API Admin"). Never commit it or paste it in chat.

Test the database side with `supabase/tests/notifications_test.sql`.

## Not yet

iPhone (needs an Apple Developer account and an APNs key), choosing which
notifications to get, and email.

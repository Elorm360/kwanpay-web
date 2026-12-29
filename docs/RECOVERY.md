# Rebuilding KwanPay's database

`supabase/migrations/` rebuilds the whole database, from nothing. On
2026-12-30 a rebuilt copy was compared with the live one: all 990 tables,
columns, rules, functions and jobs matched.

**This brings back the design, not people's data.** Accounts, balances and
history come only from a backup, and there are no automatic backups yet
(Supabase's free plan has none). Wallet keys are held by DFNS, so money in
wallets isn't lost with the database, but the record of whose wallet is whose
is. Until backups exist, treat the live database as the only copy.

## Every change is checked

CI rebuilds an empty database from the migrations and runs every test in
`supabase/tests/` on it (the "Database rebuild and tests" job). To do the same
on a computer with Docker and the Supabase CLI:

```bash
supabase db start
bash supabase/tests/run.sh postgresql://postgres:postgres@127.0.0.1:54322/postgres
```

## Rules that keep this true

- Never change tables or functions by hand in the dashboard. Write a migration.
- Name the file with the version the live database recorded for it.
- To check for hand-made changes, run `supabase/schema_fingerprint.sql` on the
  live database and on a rebuilt one. Any line that differs is a change
  nobody wrote down.
- `202605280001_original_tables.sql` was written afterwards, so the live
  history doesn't list it. Before the first `supabase db push` to the live
  project, record it: `supabase migration repair --status applied 202605280001`.

## Moving to a new Supabase project

1. Create the project (Postgres 17, West Europe) and run the migrations in
   file-name order.
2. If there is a backup, restore its data.
3. In Vault, add `project_url` (see `docs/NOTIFICATIONS.md`). The migrations
   make `payment_worker_secret` themselves.
4. Deploy the Edge Functions. `payment-worker` and `system-monitor` need JWT
   verification **off**; the others need it on.
5. Add the Edge Function secrets again: `DFNS_API_URL`, `DFNS_APP_ORIGIN`,
   `DFNS_AUTH_TOKEN`, `DFNS_CRED_ID`, `DFNS_ORG_ID`, `DFNS_PRIVATE_KEY`,
   `FIREBASE_SERVICE_ACCOUNT`. Optional: `BETA_TEST_MONEY_USDC`,
   `SPONSOR_DAILY_ACTIVATIONS`, `SPONSOR_LOW_XLM`.
6. In Authentication, set the site address, email sender and templates
   (`docs/AUTH_EMAILS.md`), 6-digit codes, and the password rules: 8
   characters with small and capital letters, numbers and symbols.
7. Give both Vercel projects the new address and keys. The website also needs
   `SUPABASE_SERVICE_ROLE_KEY`.
8. The Android app has the address built in, so testers need a new version.
9. Put the new address in the web app's security rules
   (`kwanpay_app/vercel.json`).
10. Run the tests, then make one payment.

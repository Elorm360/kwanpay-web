# Problem alerts

KwanPay checks itself every ten minutes and tells its admins when something
breaks, and again when it clears.

| Alert | When |
|---|---|
| The wallet service has stopped working | Two failed DFNS checks in a row (a read and an unsent signature) |
| The payment network can't be reached | Two failed Horizon checks in a row |
| The fee account is running low | Under 1,000 test XLM to spend (`SPONSOR_LOW_XLM` changes it) |
| A payment didn't finish | A payer started a request and nothing was confirmed ten minutes after their two-minute reservation |
| Money has been waiting for a day | A send or withdrawal still Pending after 24 hours |
| Phone notifications aren't being sent | One is unsent after ten minutes though the person has a phone |
| The books don't agree / the nightly check has stopped | `ledger_checks` shows a problem, or none in 36 hours |
| The outside checks have stopped | No report from `system-monitor` in 30 minutes |

## Two ways they reach you

1. **Phones.** `system_monitor_tick()` (pg_cron) calls the `system-monitor`
   Edge Function, which reports to `record_monitor_results()`.
   `check_system()` opens and clears rows in `system_alerts`, and each change
   writes a notification to everyone in `alert_recipients`. Choose them at
   `/admin/alerts` (admin or owner), and send a test from there. A phone gets
   alerts for the account signed in on it, so add every account you use.
2. **Email from GitHub.** `.github/workflows/health.yml` asks
   `https://www.kwanpay.app/api/health` every hour. This works when KwanPay
   itself is down: no answer, no recent checks, or an open problem all fail
   the run, and GitHub emails whoever last changed the schedule. It repeats
   hourly until fixed. Alerts about one person's payment don't fail it.
   GitHub pauses schedules in public repositories after 60 days without
   activity, and says so by email.

## Set-up, once per environment

1. Run the migration.
2. Deploy `system-monitor` with JWT verification **off**: it checks the
   `x-worker-secret` header itself. It uses the DFNS secrets already set and
   the Vault secrets described in `docs/NOTIFICATIONS.md`.
3. At `/admin/alerts`, add who gets alerts and send a test.

Test the database side with `supabase/tests/problem_alerts_test.sql`.

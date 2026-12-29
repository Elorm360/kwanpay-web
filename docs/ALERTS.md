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
| The daily backup has stopped | No backup stored and tested in 36 hours (`docs/BACKUPS.md`) |
| The outside checks have stopped | No report from `system-monitor` in 30 minutes |

## Three ways they reach you

1. **Phones.** `system_monitor_tick()` (pg_cron) calls the `system-monitor`
   Edge Function, which reports to `record_monitor_results()`.
   `check_system()` opens and clears rows in `system_alerts`, and each change
   writes a notification to everyone in `alert_recipients`. Choose them at
   `/admin/alerts` (admin or owner), and send a test from there. A phone gets
   alerts for the account signed in on it, so add every account you use.
2. **Email from UptimeRobot.** It asks `https://www.kwanpay.app/api/health`
   every five minutes and emails when the answer lacks `"ok":true`, then again
   when it's back. This works when KwanPay itself is down: no answer, no
   recent checks, or an open problem all count. Alerts about one person's
   payment don't.
3. **Email from GitHub**, as a backup. `.github/workflows/health.yml` asks the
   same page and GitHub emails whoever last changed the schedule. It is set to
   run hourly, but GitHub often starts it hours late, so don't rely on it.
   GitHub pauses schedules in public repositories after 60 days without
   activity, and says so by email.

## Set-up, once per environment

1. Run the migration.
2. Deploy `system-monitor` with JWT verification **off**: it checks the
   `x-worker-secret` header itself. It uses the DFNS secrets already set and
   the Vault secrets described in `docs/NOTIFICATIONS.md`.
3. At `/admin/alerts`, add who gets alerts and send a test.
4. In UptimeRobot (the free plan is enough), add a **Keyword** monitor for
   `https://www.kwanpay.app/api/health` with the keyword `"ok":true`, set to
   start an incident when the keyword **does not exist**. Send a test
   notification.

Test the database side with `supabase/tests/problem_alerts_test.sql`.

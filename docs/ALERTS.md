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
| Someone is probing KwanPay | One address was refused five or more different things the app never asks for, within 25 minutes |
| A blocked account tried to sign in | Any try |
| Someone may be guessing passwords | Ten wrong app passwords from one address within 25 minutes |
| Wrong admin passwords, or codes | Five wrong passwords for one admin or from one address, or three codes tried without getting in |
| Sign-ups have jumped | Ten new accounts in an hour. Expect one after inviting a group |
| Few wallets left, or none | Two or fewer left in the wallet plan (`docs/RECOVERABLE_WALLETS.md`) |
| Today's new wallets are used up | The daily limit was reached. Expect one after inviting a group |
| The break-in check has stopped | Three failed reads of the request logs in a row |

The break-in alerts close by themselves an hour after the last sign, without a
message. At most five of a kind stay open, so an attack from many addresses
can't flood a phone. They are `check_threats()`, `record_threats()` and
`supabase/functions/_shared/log-watch.ts`. When the app starts using a new
table or function, add it to the lists in that file.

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
   payment or running out of new wallets don't, and neither do break-in alerts: a stranger must not be able
   to make KwanPay look down. Those have a second monitor, on a private
   address shown at `/admin/alerts`.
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
5. For break-in alerts, make a Supabase access token limited to **this project**
   and to **Logs, read only**, and save it as the Edge Function secret
   `KWANPAY_LOGS_TOKEN`. Without it, only the admin sign-in and sign-up alerts
   work. When it expires, "The break-in check has stopped" arrives.
6. At `/admin/alerts`, choose **Copy the address** under Break-in emails and
   add it to UptimeRobot as a second **Keyword** monitor with the keyword
   `"quiet":true`, starting an incident when it **does not exist**. Changing
   `ADMIN_SESSION_SECRET` changes this address.

Test the database side with `supabase/tests/problem_alerts_test.sql` and
`supabase/tests/threat_alerts_test.sql`.

# Backups

Every night at 02:17 UTC, a job in the private `kwanpay-backups` repository:

1. copies KwanPay's data with a login that can only read,
2. locks the copy, so only the backup key can open it,
3. stores it there, under Releases,
4. rebuilds an empty database and restores the copy into it, checking every
   table's rows and contents,
5. tells KwanPay it worked, and removes copies older than 35 days.

If step 5 doesn't happen for 36 hours, admins get a problem alert, and
`/api/health` reports it. GitHub also emails when a run fails.

## What is in a backup

Everything in our own tables (people, wallets, payments, the books, admins),
sign-in accounts with their protected passwords, and the database's design.

**Not in it:**

- **ID photos.** They are files, not rows. Copying them would need the
  project's master key on GitHub. People can send theirs again.
- **Secrets** (DFNS, Firebase, Vault). `docs/RECOVERY.md` lists what to add.
- **Anything since the last run**: up to a day.
- **Money in wallets.** It isn't in the database, so it isn't lost with it.

Someone who asks us to delete their data stays in the copies for up to 35 days.

## Set-up, once

1. Run the migration `*_database_backups.sql` on the live database.
2. In the project folder: `node supabase/backup/setup.mjs`. It makes the key,
   the private repository and the login's password, then copies one line of SQL.
3. Paste that line in Supabase, SQL Editor, and run it. Press Enter in the
   terminal to start the first backup.
4. Save `Documents\kwanpay-backup-key.pem` in your password manager and on a
   USB stick. **Without it, no backup can be opened.** Never commit or send it.

Running step 2 again keeps the key and makes a new password.

## Restoring

Needs Linux (or WSL), the Postgres 17 tools and `openssl`.

1. Build a new Supabase project: step 1 of `docs/RECOVERY.md`.
   Use the migrations from the day of the backup.
2. Download the newest `.backup` file from the Releases page.
3. Set `PGHOST`, `PGPORT`, `PGUSER`, `PGDATABASE` and `PGPASSWORD` for the
   **new** project, then:

   ```bash
   bash supabase/backup/restore.sh kwanpay-2026-12-30-0217.backup kwanpay-backup-key.pem
   ```

It refuses a database that already has accounts, so it can't overwrite the
live one. If anything differs from the backup, it keeps nothing.

Then carry on from step 3 of `docs/RECOVERY.md`.

Practise this twice a year with the real key: the nightly test proves the copy
is good, not that you can still open it.

CI practises the whole thing with made-up people on every pull request
(`supabase/tests/backup_roundtrip.sh`).

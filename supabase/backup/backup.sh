#!/usr/bin/env bash
# Copies KwanPay's data and locks it so only the backup key can open it.
#   bash supabase/backup/backup.sh <lock certificate> <empty folder>
# Connects with the usual PGHOST, PGUSER, PGPASSWORD... settings, and only
# reads. Leaves the locked file in the folder, and the open copy in
# <folder>/open for the test restore. See docs/BACKUPS.md.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
lock=$(realpath "$1")
mkdir -p "$2/open"
out=$(realpath "$2")
export OPEN="$out/open"
umask 077

# One moment in time for everything: the counts and the copy share a snapshot.
psql -X -q -A -t -v ON_ERROR_STOP=1 -v here="$here" -v open="$OPEN" <<'SQL'
begin transaction isolation level repeatable read, read only;
select pg_export_snapshot() as snapshot \gset
\setenv SNAPSHOT :snapshot
\cd :open
\o counts.txt
\i :here/counts.sql
\o versions.txt
select version from supabase_migrations.schema_migrations order by version;
\o
\! pg_dump --snapshot="$SNAPSHOT" --format=custom --data-only --no-owner --table='public.*' --table=auth.users --table=auth.identities --table=auth.mfa_factors --file=data.dump
\if :SHELL_ERROR
  \echo 'The copy failed.'
  select 1 / 0;
\endif
\! pg_dump --snapshot="$SNAPSHOT" --schema-only --no-owner --schema=public --file=design.sql
\if :SHELL_ERROR
  \echo 'Copying the design failed.'
  select 1 / 0;
\endif
commit;
SQL

for file in counts.txt versions.txt data.dump design.sql; do
  [ -s "$OPEN/$file" ] || { echo "Nothing was written to $file."; exit 1; }
done

name="kwanpay-$(date -u +%Y-%m-%d-%H%M).backup"
tar -C "$OPEN" -czf - counts.txt versions.txt data.dump design.sql |
  openssl cms -encrypt -binary -aes-256-gcm -outform DER -out "$out/$name" -recip "$lock"
echo "$name: $(wc -l < "$OPEN/counts.txt") tables, $(stat -c %s "$out/$name") bytes, locked."

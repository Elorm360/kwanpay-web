#!/usr/bin/env bash
# Puts a backup into a new KwanPay database, and proves it is all there.
#   bash supabase/backup/restore.sh <file.backup> <key.pem>
#   bash supabase/backup/restore.sh <open folder>
# The database must already have been built from the migrations and have no
# accounts, so this can't overwrite the live one. Connects with PGHOST,
# PGUSER, PGPASSWORD... If anything differs, nothing is kept.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)

if [ -d "$1" ]; then
  OPEN=$(realpath "$1")
else
  OPEN=$(mktemp -d)
  trap 'rm -rf "$OPEN"' EXIT
  openssl cms -decrypt -binary -inform DER -in "$1" -inkey "$2" -out "$OPEN/all.tgz"
  tar -C "$OPEN" -xzf "$OPEN/all.tgz"
fi
export OPEN
pg_restore --data-only --no-owner --file="$OPEN/data.sql" "$OPEN/data.dump"

psql -X -q -A -t -v ON_ERROR_STOP=1 -v here="$here" -v open="$OPEN" <<'SQL'
begin;
do $$
begin
  if exists (select 1 from auth.users) then
    raise exception 'This database already has accounts. Restore into a new one.';
  end if;
end $$;
-- No triggers while loading: they would pay, notify and count everything twice.
set session_replication_role = replica;
-- The migrations add a few rows of their own. The backup has those too.
do $$
begin
  execute (select 'truncate ' || string_agg(format('%I.%I', schemaname, tablename), ', ')
    from pg_tables where schemaname = 'public');
end $$;
\cd :open
\o /dev/null
\i data.sql
\o restored.txt
\i :here/counts.sql
\o
\! diff counts.txt restored.txt > different.txt
\if :SHELL_ERROR
  \echo 'The restored data differs from the backup in these tables:'
  \! grep '^[<>]' different.txt | cut -d' ' -f2 | sort -u
  select 1 / 0;
\endif
commit;
SQL
echo "Restored, and identical to the backup: $(wc -l < "$OPEN/counts.txt") tables."

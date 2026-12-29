#!/usr/bin/env bash
# Practises losing everything: fills the local database with made-up people
# and payments, backs it up, wipes it, and restores it.
#   bash supabase/tests/backup_roundtrip.sh
# WIPES the database that `supabase db start` made. Never uses another one.
set -euo pipefail
cd "$(dirname "$0")/../.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export PGHOST=127.0.0.1 PGPORT=54322 PGDATABASE=postgres PGUSER=postgres PGPASSWORD=postgres
sql() { psql -X -q -A -t -v ON_ERROR_STOP=1 "$@"; }
fail() { echo "FAILED  $1"; exit 1; }

# The ledger test makes people, payments, payouts and refunds. Here it stays.
sed "s/raise exception 'LEDGER_TESTS_PASSED/raise notice 'LEDGER_TESTS_PASSED/" supabase/tests/ledger_flow_test.sql | sql 2> /dev/null
sql <<'SQL'
insert into public.app_feedback (user_id, kind, message)
select id, 'idea', E'Medaase 🇬🇭 "GH₵5"\n\ttab, \\ slash, ''quote''' from auth.users;
SQL
[ "$(sql -c 'select count(*) from public.transactions')" -ge 5 ] || fail "no made-up payments to back up"

# The real login, with a password set the way setup.mjs sets it.
node --input-type=module -e 'import { passwordSql } from "./supabase/backup/setup.mjs"; console.log(passwordSql("made-up-password"))' | sql
backup_login() { PGUSER=kwanpay_backup PGPASSWORD=made-up-password "$@"; }
if backup_login psql -X -q -c "delete from public.app_feedback" 2> /dev/null; then fail "the backup login can delete"; fi
if backup_login psql -X -q -c "select decrypted_secret from vault.decrypted_secrets" > /dev/null 2>&1; then fail "the backup login can read the vault"; fi

for name in right wrong; do
  openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-384 -nodes -keyout "$work/$name.pem" -out "$work/$name.crt" -days 2 -subj "/CN=test" 2> /dev/null
done
backup_login bash supabase/backup/backup.sh "$work/right.crt" "$work/made"
backup_login psql -X -q -v ON_ERROR_STOP=1 -c "select public.record_backup(1)" > /dev/null
file=$(ls "$work"/made/*.backup)
if grep -aq "test.invalid" "$file"; then fail "the locked file can be read"; fi
cp -r supabase "$work/copy"
bash "$work/copy/backup/match-migrations.sh" "$work/made/open"
[ "$(ls "$work/copy/migrations" | wc -l)" = "$(ls supabase/migrations | wc -l)" ] || fail "migrations went missing"

if bash supabase/backup/restore.sh "$file" "$work/right.pem" > /dev/null 2>&1; then fail "it restored over existing accounts"; fi
supabase db reset --local > /dev/null 2>&1
[ "$(sql -c 'select count(*) from auth.users')" = 0 ] || fail "the database wasn't wiped"
if bash supabase/backup/restore.sh "$file" "$work/wrong.pem" > /dev/null 2>&1; then fail "the wrong key opened it"; fi
bash supabase/backup/restore.sh "$file" "$work/right.pem"
[ "$(sql -c "select count(*) from public.app_feedback where message like '%🇬🇭%'")" = 2 ] || fail "the restored feedback is wrong"

# It must also notice when something is missing.
supabase db reset --local > /dev/null 2>&1
sed -i -E '/^public\.app_feedback /s/ 2 / 3 /' "$work/made/open/counts.txt"
if bash supabase/backup/restore.sh "$work/made/open" > "$work/said" 2>&1; then fail "it missed a lost row"; fi
grep -q "public.app_feedback" "$work/said" || { cat "$work/said"; fail "it didn't say what was lost"; }
[ "$(sql -c 'select count(*) from auth.users')" = 0 ] || fail "a bad restore was kept"
echo "passed  backup_roundtrip.sh"

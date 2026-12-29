#!/usr/bin/env bash
# Runs every database test. Each one ends by raising "..._PASSED" on purpose,
# which undoes everything it did.
#   bash supabase/tests/run.sh <database address>
set -uo pipefail
cd "$(dirname "$0")"

failed=0
for file in *.sql; do
  output=$(psql "$1" -X -q -v ON_ERROR_STOP=1 -f "$file" 2>&1)
  if grep -qE 'ERROR: +[A-Z_]+_PASSED' <<<"$output"; then
    echo "passed  $file"
  else
    echo "FAILED  $file"
    echo "$output"
    failed=1
  fi
done
exit "$failed"

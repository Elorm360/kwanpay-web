#!/usr/bin/env bash
# Leaves only the migrations the backed-up database had, so the test restore
# rebuilds it as it was, not as the newest code wants it.
#   bash supabase/backup/match-migrations.sh <open folder>
# Removes files, so only run it in a throwaway checkout.
set -euo pipefail
versions="$1/versions.txt"
cd "$(dirname "$0")/../migrations"
while read -r version; do
  compgen -G "${version}_*.sql" > /dev/null || { echo "The live database has migration $version, but the project doesn't."; exit 1; }
done < "$versions"
for file in *.sql; do
  version=${file%%_*}
  # Written afterwards, so the live history doesn't list it.
  [ "$version" = 202605280001 ] && continue
  grep -qx "$version" "$versions" || { echo "Not live yet, left out: $file"; rm -- "$file"; }
done

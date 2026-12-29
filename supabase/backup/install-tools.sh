#!/usr/bin/env bash
# Puts pg_dump 17 on a GitHub runner: it must be as new as the live database.
set -euo pipefail
sudo /usr/share/postgresql-common/pgdg/apt.postgresql.org.sh -y > /dev/null
sudo apt-get install -y -qq postgresql-client-17 > /dev/null
echo /usr/lib/postgresql/17/bin >> "$GITHUB_PATH"
/usr/lib/postgresql/17/bin/pg_dump --version

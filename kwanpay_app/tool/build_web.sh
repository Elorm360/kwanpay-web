#!/usr/bin/env bash
# Builds the web app into build/web. Vercel runs this for app.kwanpay.app;
# it also works on any computer that already has Flutter.
# Needs SUPABASE_URL and SUPABASE_ANON_KEY (public values, as in the app).
set -euo pipefail
cd "$(dirname "$0")/.."

version=3.47.2
commit=d3b14c876900e553bc736ca19295fc09e3853e8e

if ! command -v flutter >/dev/null; then
  git clone --quiet --depth 1 --branch "$version" https://github.com/flutter/flutter.git "$HOME/flutter"
  [ "$(git -C "$HOME/flutter" rev-parse HEAD)" = "$commit" ] || { echo "Unexpected Flutter commit"; exit 1; }
  export PATH="$HOME/flutter/bin:$PATH"
fi

if [ ! -f .env ]; then
  : "${SUPABASE_URL:?Set SUPABASE_URL}" "${SUPABASE_ANON_KEY:?Set SUPABASE_ANON_KEY}"
  printf 'SUPABASE_URL=%s\nSUPABASE_ANON_KEY=%s\n' "$SUPABASE_URL" "$SUPABASE_ANON_KEY" > .env
fi

# --no-web-resources-cdn: serve every script ourselves. --csp: no generated code.
flutter build web --release --csp --no-web-resources-cdn --no-wasm-dry-run \
  --dart-define-from-file=.env
rm -f build/web/assets/.env

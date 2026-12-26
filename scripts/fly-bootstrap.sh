#!/usr/bin/env bash
# One-time setup of a Fly environment: app, volume, SETUP_CODE secret, and a deploy
# token stored as a GitHub secret. Run from your machine with flyctl and gh logged in:
#   bash scripts/fly-bootstrap.sh qa
#   bash scripts/fly-bootstrap.sh prod
set -euo pipefail
cd "$(dirname "$0")/.."

env=${1:-}
case "$env" in
  qa) secret=FLY_API_TOKEN_QA; retention=() ;;
  prod) secret=FLY_API_TOKEN_PROD; retention=(--snapshot-retention 14) ;;
  *) echo "Usage: $0 qa|prod" >&2; exit 1 ;;
esac
for tool in flyctl gh openssl; do
  command -v "$tool" >/dev/null || { echo "$tool not found." >&2; exit 1; }
done

config="fly.$env.toml"
app=$(sed -n 's/^app = "\(.*\)"/\1/p' "$config")
test -n "$app" || { echo "No app line in $config." >&2; exit 1; }
region=$(sed -n 's/^primary_region = "\(.*\)"/\1/p' "$config")

echo "== $app ($region)"
flyctl apps create "$app"
flyctl volumes create admin_scouts_data --app "$app" --region "$region" --size 1 "${retention[@]}" --yes

code=$(openssl rand -hex 6)
flyctl secrets set "SETUP_CODE=$code" --app "$app" --stage
flyctl tokens create deploy --app "$app" | gh secret set "$secret" --repo 99emeunite/admin-scouts

echo
echo "Done. Setup code for $app (to create the first account): $code"
echo "Keep it: it is only shown once."

#!/usr/bin/env bash
# One-time setup of qa's Mailpit (fly.mail.toml): the app, the password of its page, its machine.
# Run from your machine with flyctl logged in; if asked, choose the organization of the qa app,
# whose private network is the only way to its SMTP port:
#   bash scripts/fly-mail-bootstrap.sh
set -euo pipefail
cd "$(dirname "$0")/.."

for tool in flyctl openssl; do
  command -v "$tool" >/dev/null || { echo "$tool not found." >&2; exit 1; }
done

app=$(sed -n 's/^app = "\(.*\)"/\1/p' fly.mail.toml)
test -n "$app" || { echo "No app line in fly.mail.toml." >&2; exit 1; }

echo "== $app"
flyctl apps create "$app"
password=$(openssl rand -hex 8)
flyctl secrets set "MP_UI_AUTH=qa:$password" --app "$app" --stage
flyctl deploy --config fly.mail.toml --ha=false

echo
echo "Done. qa's e-mails are read at https://$app.fly.dev, user « qa », password: $password"
echo "Keep it: it is only shown once."

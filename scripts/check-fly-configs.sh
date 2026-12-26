#!/usr/bin/env bash
# qa and prod must run the same configuration, apart from the app name, idle settings, Google
# client id (one Google Cloud project per environment), the names of their folder in the Drive and of
# their calendar of the rooms, their address and where their e-mails go. qa's go to the Mailpit of
# fly.mail.toml and nowhere else: it never writes to a member.
set -euo pipefail
cd "$(dirname "$0")/.."
strip() { sed -E 's/^[[:space:]]+//' "$1" | grep -vE '^(app|auto_stop_machines|min_machines_running|GOOGLE_CLIENT_ID|DRIVE_FOLDER|ROOMS_CALENDAR|SMTP_HOST|SMTP_PORT|MAIL_FROM|APP_URL) =|^# Fly\.io config for the'; }
if ! diff <(strip fly.qa.toml) <(strip fly.prod.toml); then
  echo "fly.qa.toml and fly.prod.toml differ beyond app, auto_stop_machines, min_machines_running, GOOGLE_CLIENT_ID, DRIVE_FOLDER, ROOMS_CALENDAR, SMTP_HOST, SMTP_PORT, MAIL_FROM and APP_URL." >&2
  exit 1
fi
mailpit=$(sed -n 's/^app = "\(.*\)"/\1/p' fly.mail.toml)
if [ "$(sed -nE 's/^[[:space:]]*SMTP_HOST = "(.*)"/\1/p' fly.qa.toml)" != "$mailpit.internal" ]; then
  echo "fly.qa.toml must send qa's e-mails to its Mailpit: SMTP_HOST = \"$mailpit.internal\" (fly.mail.toml)." >&2
  exit 1
fi
for f in fly.qa.toml fly.prod.toml; do
  app=$(sed -n 's/^app = "\(.*\)"/\1/p' "$f")
  if ! grep -qE "^[[:space:]]*APP_URL = \"https://$app\.fly\.dev\"" "$f"; then
    echo "$f must give its own address to its members: APP_URL = \"https://$app.fly.dev\"." >&2
    exit 1
  fi
done
echo "Fly configs in sync."

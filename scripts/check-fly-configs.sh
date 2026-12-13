#!/usr/bin/env bash
# qa and prod must run the same configuration, apart from the app name, idle settings and
# Google client id (one Google Cloud project per environment).
set -euo pipefail
cd "$(dirname "$0")/.."
strip() { sed -E 's/^[[:space:]]+//' "$1" | grep -vE '^(app|auto_stop_machines|min_machines_running|GOOGLE_CLIENT_ID) =|^# Fly\.io config for the'; }
if ! diff <(strip fly.qa.toml) <(strip fly.prod.toml); then
  echo "fly.qa.toml and fly.prod.toml differ beyond app, auto_stop_machines, min_machines_running and GOOGLE_CLIENT_ID." >&2
  exit 1
fi
echo "Fly configs in sync."

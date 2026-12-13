#!/usr/bin/env bash
# Whether a commit is newer than the one a Fly app runs, as its server says it (not the image tag:
# a deploy that went live can fail before the tag moves). Prints the status, then the live commit:
# "ahead <sha>" or "identical <sha>" when it is newer or the same; "behind <sha>" or
# "diverged <sha>" when not; "unknown" when the app does not say. Fails if GitHub does not answer.
# Usage: GH_TOKEN=… GITHUB_REPOSITORY=owner/repo scripts/newer-than-live.sh <fly app> <sha>
set -euo pipefail
app=$1 sha=$2
live=$(curl -fsS --retry 12 --retry-delay 5 --retry-all-errors "https://$app.fly.dev/api/auth/status" \
  | jq -r '.revision // empty' || true)
if ! [[ "$live" =~ ^[0-9a-f]{40}$ ]]; then
  echo unknown
  exit 0
fi
status=$(gh api "repos/$GITHUB_REPOSITORY/compare/$live...$sha" --jq .status)
echo "$status $live"

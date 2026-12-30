#!/usr/bin/env bash
# Visits the site every two seconds, as a visitor would, and prints what came back. Ctrl+C stops it and prints a summary.
#   bash scripts/watch-app.sh [address] [logfile]
set -uo pipefail # no -e: a failed request is a result here, not a reason to stop

URL="${1:-https://app.ajwportfolio.uk/}"
LOG="${2:-watch-$(date +%H%M).log}"

summary() {
  echo
  echo "Requests by status (000 means no answer at all):"
  awk '{ n[$2]++; if ($3 + 0 > max) max = $3 + 0 } END { for (c in n) print "  " c ": " n[c]; print "Slowest: " max "s" }' "$LOG"
  echo "Saved in $LOG"
  exit 0
}
trap summary INT TERM

echo "Watching $URL. Ctrl+C to stop."
while true; do
  # Longer than Cloudflare's own limit, so a 524 shows as a 524
  RESULT=$(curl --silent --output /dev/null --max-time 140 --write-out '%{http_code} %{time_total}' "$URL")
  echo "$(date +%H:%M:%S) $RESULT" | tee -a "$LOG"
  sleep 2
done
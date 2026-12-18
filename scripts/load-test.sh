#!/bin/bash
. "$(dirname "$0")/lib.sh"
url=$(app_url)
stamp=$(date -u +%Y%m%dT%H%M%SZ)
mkdir -p "$ROOT/evidence"
"$ROOT/scripts/hpa-watch.sh" 1080 >"$ROOT/evidence/load-test-$stamp-scaling.log" 2>&1 &
watcher=$!
trap 'kill "$watcher" 2>/dev/null || true' EXIT
if command -v k6 >/dev/null 2>&1; then
  BASE_URL="$url" k6 run "$ROOT/loadtest/steady.js" | tee "$ROOT/evidence/load-test-$stamp-k6.txt"
else
  docker run --rm -i -e BASE_URL="$url" -e RATE="${RATE:-60}" -e HOLD="${HOLD:-10m}" grafana/k6 run - <"$ROOT/loadtest/steady.js" | tee "$ROOT/evidence/load-test-$stamp-k6.txt"
fi
say "keep watching scale-in for 6 more minutes"
sleep 360
kill "$watcher" 2>/dev/null || true
echo "scaling log: $ROOT/evidence/load-test-$stamp-scaling.log"

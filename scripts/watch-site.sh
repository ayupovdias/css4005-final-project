#!/bin/bash
. "$(dirname "$0")/lib.sh"
url=${URL:-$(app_url)}
path=${1:-/readyz}
duration=${2:-300}
log=${LOG:-$ROOT/evidence/watch-$(date -u +%Y%m%dT%H%M%SZ).log}
mkdir -p "$(dirname "$log")"
end=$(($(date +%s) + duration))
ok=0
fail=0
first_fail=""
last_fail=""
echo "watching $url$path for $duration s, log $log"
while [ "$(date +%s)" -lt "$end" ]; do
  code=$(curl -k -s -o /dev/null -m 3 -w '%{http_code}' "$url$path" || true)
  stamp=$(now)
  echo "$stamp $code" >>"$log"
  if [ "$code" = "200" ]; then
    ok=$((ok + 1))
  else
    fail=$((fail + 1))
    first_fail=${first_fail:-$stamp}
    last_fail=$stamp
    echo "$stamp $code"
  fi
  sleep 1
done
echo "requests ok=$ok failed=$fail first_failure=${first_fail:-none} last_failure=${last_fail:-none}"

#!/bin/bash
. "$(dirname "$0")/lib.sh"
secret_id="$PREFIX/db/app_rw"
new_password() {
  local candidate
  while :; do
    candidate=$(LC_ALL=C tr -dc 'A-Za-z0-9' </dev/urandom | head -c 24)
    if [[ "$candidate" =~ [A-Z] && "$candidate" =~ [a-z] && "$candidate" =~ [0-9] ]]; then
      printf '%s' "$candidate"
      return 0
    fi
  done
}
stamp=$(date -u +%Y%m%dT%H%M%SZ)
mkdir -p "$ROOT/evidence"
LOG="$ROOT/evidence/rotation-$stamp-watch.log" "$ROOT/scripts/watch-site.sh" /api/items 600 &
watcher=$!
trap 'kill "$watcher" 2>/dev/null || true; rm -f "${tmp:-}"' EXIT
tmp=$(mktemp)
chmod 0600 "$tmp"
new_password >"$tmp"
say "$(now) 1. store the new password as AWSPENDING in Secrets Manager"
pending=$(aws secretsmanager put-secret-value --secret-id "$secret_id" --secret-string "file://$tmp" --version-stages AWSPENDING --query VersionId --output text)
current=$(aws secretsmanager describe-secret --secret-id "$secret_id" --query 'VersionIdsToStages' --output json | jq -r 'to_entries[] | select(.value | index("AWSCURRENT")) | .key')
echo "pending version $pending, current version $current"
say "$(now) 2. MySQL accepts both passwords (dual password, RETAIN CURRENT PASSWORD)"
on_role mysql-primary "/usr/local/sbin/mysql-rotate-app-rw add"
say "$(now) 3. promote the new version to AWSCURRENT"
aws secretsmanager update-secret-version-stage --secret-id "$secret_id" --version-stage AWSCURRENT --move-to-version-id "$pending" --remove-from-version-id "$current"
aws secretsmanager update-secret-version-stage --secret-id "$secret_id" --version-stage AWSPENDING --remove-from-version-id "$pending"
say "$(now) 4. refresh the Kubernetes Secret and roll the pods one by one"
on_role k3s-server "/usr/local/sbin/platform-sync-secrets && kubectl -n thesis rollout restart deployment/thesis-topics && kubectl -n thesis rollout status deployment/thesis-topics --timeout=300s"
say "$(now) 5. discard the old password"
on_role mysql-primary "/usr/local/sbin/mysql-rotate-app-rw discard"
sleep 15
kill "$watcher" 2>/dev/null || true
wait "$watcher" 2>/dev/null || true
echo "failed requests during the rotation: $(awk '$2 != "200"' "$ROOT/evidence/rotation-$stamp-watch.log" | wc -l)"

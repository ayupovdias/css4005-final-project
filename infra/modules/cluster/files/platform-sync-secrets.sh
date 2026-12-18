#!/bin/bash
set -euo pipefail
. /usr/local/sbin/platform-lib
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
chmod 0700 "$work"
ensure_namespace "$APP_NAMESPACE"
ensure_namespace monitoring
db_password=$(secret "$SECRET_DB_APP_RW")
secret_key=$(secret "$SECRET_APP_KEY")
grafana_password=$(secret "$SECRET_GRAFANA")
ro_password=$(secret "$SECRET_DB_APP_RO")
printf '%s' "$db_password" >"$work/db_password"
printf '%s' "$secret_key" >"$work/secret_key"
printf 'admin' >"$work/admin-user"
printf '%s' "$grafana_password" >"$work/admin-password"
printf '%s' "$ro_password" >"$work/db-ro-password"
kubectl -n "$APP_NAMESPACE" create secret generic app-secrets \
  --from-file=db_password="$work/db_password" \
  --from-file=secret_key="$work/secret_key" \
  --dry-run=client -o yaml | kubectl apply --server-side --force-conflicts -f - >/dev/null
kubectl -n monitoring create secret generic grafana-credentials \
  --from-file=admin-user="$work/admin-user" \
  --from-file=admin-password="$work/admin-password" \
  --from-file=db-ro-password="$work/db-ro-password" \
  --dry-run=client -o yaml | kubectl apply --server-side --force-conflicts -f - >/dev/null
log "kubernetes secrets synced from Secrets Manager"

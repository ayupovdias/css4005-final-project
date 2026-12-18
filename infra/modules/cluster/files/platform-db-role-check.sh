#!/bin/bash
set -euo pipefail
. /usr/local/sbin/platform-lib
work=$(mktemp -d)
trap 'rm -rf "$work"; kubectl -n "$APP_NAMESPACE" delete job db-role-check --ignore-not-found >/dev/null; kubectl -n "$APP_NAMESPACE" delete secret db-role-check --ignore-not-found >/dev/null' EXIT
chmod 0700 "$work"
rw=$(secret "$SECRET_DB_APP_RW")
ro=$(secret "$SECRET_DB_APP_RO")
printf '%s' "$rw" >"$work/rw"
printf '%s' "$ro" >"$work/ro"
kubectl -n "$APP_NAMESPACE" create secret generic db-role-check --from-file=rw="$work/rw" --from-file=ro="$work/ro" --dry-run=client -o yaml | kubectl apply --server-side --force-conflicts -f - >/dev/null
DB_HOST=$(param "$PARAM_DB_HOST")
kubectl -n "$APP_NAMESPACE" delete job db-role-check --ignore-not-found >/dev/null
render /opt/platform/jobs/db-role-check.yaml >"$work/job.yaml"
check_placeholders "$work/job.yaml"
kubectl apply -f "$work/job.yaml" >/dev/null
kubectl -n "$APP_NAMESPACE" wait --for=condition=complete --timeout=180s job/db-role-check >/dev/null || true
kubectl -n "$APP_NAMESPACE" logs job/db-role-check

#!/bin/bash
set -euo pipefail
. /usr/local/sbin/platform-lib
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
chmod 0700 "$work"
ensure_namespace "$APP_NAMESPACE"
token=$(aws ecr get-login-password --region "$REGION")
auth=$(printf 'AWS:%s' "$token" | base64 -w0)
printf '{"auths":{"%s":{"auth":"%s"}}}' "$ECR_REGISTRY" "$auth" >"$work/config.json"
kubectl -n "$APP_NAMESPACE" create secret generic ecr-pull \
  --type=kubernetes.io/dockerconfigjson \
  --from-file=.dockerconfigjson="$work/config.json" \
  --dry-run=client -o yaml | kubectl apply --server-side --force-conflicts -f - >/dev/null
log "ECR pull secret refreshed for $ECR_REGISTRY"

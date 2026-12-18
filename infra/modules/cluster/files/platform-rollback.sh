#!/bin/bash
set -euo pipefail
. /usr/local/sbin/platform-lib
target=${1:-previous}
if [ "$target" = "previous" ]; then
  current=$(kubectl -n "$APP_NAMESPACE" get deployment "$APP_NAME" -o jsonpath='{.spec.template.spec.containers[0].image}')
  current=${current##*:}
  target=$(kubectl -n "$APP_NAMESPACE" get rs -l "app.kubernetes.io/name=$APP_NAME" -o json | jq -r --arg current "$current" '
    [.items[] | {rev: (.metadata.annotations["deployment.kubernetes.io/revision"] // "0" | tonumber), tag: (.spec.template.spec.containers[0].image | split(":") | last)}]
    | sort_by(.rev) | reverse | map(.tag) | map(select(. != $current)) | first // empty')
  if [ -z "$target" ]; then
    log "no previous image in the ReplicaSet history"
    exit 1
  fi
  log "current image $current, rolling back to $target"
fi
prefix="k8s/releases/$target"
if [ -z "$(aws s3 ls "s3://$BUCKET/$prefix/" --region "$REGION" 2>/dev/null)" ]; then
  prefix=k8s/app
fi
exec /usr/local/sbin/platform-deploy "$target" "$prefix"

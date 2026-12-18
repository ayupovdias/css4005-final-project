#!/bin/bash
set -euo pipefail
. /usr/local/sbin/platform-lib
src=/opt/platform/k8s/platform
out=/opt/platform/rendered-platform.yaml
mkdir -p "$src"
aws s3 sync "s3://$BUCKET/k8s/platform/" "$src/" --delete --region "$REGION" --only-show-errors
render_dir "$src" >"$out"
check_placeholders "$out"
kubectl apply -f "$out"
log "platform manifests applied"

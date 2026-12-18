#!/bin/bash
set -euo pipefail
. /usr/local/sbin/platform-lib
now=$(date +%s)
kubectl get nodes -l platform/role=agent -o json | jq -r --argjson now "$now" '
  .items[]
  | select(any(.status.conditions[]; .type == "Ready" and .status != "True" and ($now - (.lastHeartbeatTime | fromdateiso8601)) > 600))
  | .metadata.name' | while read -r node; do
  [ -n "$node" ] || continue
  log "deleting node $node, it has not been Ready for more than 10 minutes"
  kubectl delete node "$node" --wait=false
done

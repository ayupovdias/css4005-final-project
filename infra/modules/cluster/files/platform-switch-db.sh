#!/bin/bash
set -euo pipefail
. /usr/local/sbin/platform-lib
address=${1:?usage: platform-switch-db DB_IP}
aws ssm put-parameter --region "$REGION" --name "$PARAM_DB_HOST" --type String --value "$address" --overwrite >/dev/null
release=$(cat /var/lib/platform/release 2>/dev/null || true)
if [ -n "$release" ]; then
  tag=${release%% *}
  prefix=${release#* }
else
  tag=$(param "$PARAM_IMAGE_TAG")
  prefix=k8s/app
fi
log "switching the app to the database at $address"
/usr/local/sbin/platform-deploy "$tag" "$prefix"

#!/bin/bash
set -euo pipefail
. /usr/local/sbin/platform-lib
IMAGE_TAG=${1:?usage: platform-deploy IMAGE_TAG [S3_PREFIX]}
source_prefix=${2:-k8s/app}
case "$IMAGE_TAG" in
  *[!A-Za-z0-9._-]*) log "invalid image tag $IMAGE_TAG"; exit 1 ;;
esac
exec 9>/var/lock/platform-deploy.lock
flock 9
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
aws s3 sync "s3://$BUCKET/$source_prefix/" "$work/" --region "$REGION" --only-show-errors
if [ ! -f "$work/10-configmap.yaml" ]; then
  log "no manifests in s3://$BUCKET/$source_prefix/"
  exit 1
fi
/usr/local/sbin/platform-sync-secrets
/usr/local/sbin/platform-ecr-secret
IMAGE="$ECR_REPOSITORY_URL:$IMAGE_TAG"
DB_HOST=$(param "$PARAM_DB_HOST")
CONFIG_CHECKSUM=$(render "$work/10-configmap.yaml" | sha256sum | cut -c1-16)
render_dir "$work" >"$work/rendered.yaml"
check_placeholders "$work/rendered.yaml"
log "deploying $IMAGE with database $DB_HOST"
kubectl apply -f "$work/rendered.yaml"
if ! kubectl -n "$APP_NAMESPACE" rollout status "deployment/$APP_NAME" --timeout=300s; then
  log "rollout of $IMAGE_TAG failed readiness, rolling back"
  kubectl -n "$APP_NAMESPACE" rollout undo "deployment/$APP_NAME" || true
  kubectl -n "$APP_NAMESPACE" rollout status "deployment/$APP_NAME" --timeout=300s || true
  exit 1
fi
aws ssm put-parameter --region "$REGION" --name "$PARAM_IMAGE_TAG" --type String --value "$IMAGE_TAG" --overwrite >/dev/null
mkdir -p /var/lib/platform
echo "$IMAGE_TAG $source_prefix" >/var/lib/platform/release
kubectl -n "$APP_NAMESPACE" get deployment,hpa,pods -o wide
kubectl -n "$APP_NAMESPACE" rollout history "deployment/$APP_NAME" | tail -n 6
log "deployed $IMAGE_TAG"

#!/bin/bash
set -euo pipefail
. /usr/local/sbin/platform-lib
tag=$(param "$PARAM_IMAGE_TAG" 2>/dev/null || echo none)
if [ "$tag" = "none" ]; then
  tag=$(aws ecr describe-images --region "$REGION" --repository-name "$ECR_REPOSITORY_NAME" --query 'sort_by(imageDetails,&imagePushedAt)[-1].imageTags[0]' --output text 2>/dev/null || echo none)
fi
case "$tag" in
  '' | None | none | null)
    log "no image in ECR yet, the CI pipeline will deploy the app"
    exit 0
    ;;
esac
for attempt in $(seq 1 120); do
  if timeout 3 bash -c "</dev/tcp/$DB_PRIMARY_IP/3306" 2>/dev/null; then
    break
  fi
  sleep 10
done
sleep 60
/usr/local/sbin/platform-deploy "$tag"

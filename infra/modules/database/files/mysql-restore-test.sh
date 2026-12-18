#!/bin/bash
set -euo pipefail
. /usr/local/sbin/platform-lib
key=${1:-}
if [ -z "$key" ]; then
  key=$(aws s3api list-objects-v2 --region "$REGION" --bucket "$BUCKET" --prefix backups/mysql/ --query 'sort_by(Contents,&LastModified)[-1].Key' --output text)
fi
if [ -z "$key" ] || [ "$key" = "None" ]; then
  log "no logical backup found in s3://$BUCKET/backups/mysql/"
  exit 1
fi
target="${DB_NAME}_restore_$(date -u +%Y%m%d%H%M%S)"
dump=$(mktemp /tmp/restore.XXXXXX.sql.gz)
trap 'rm -f "$dump"' EXIT
start=$(date +%s)
aws s3 cp "s3://$BUCKET/$key" "$dump" --region "$REGION" --only-show-errors
mysql -e "CREATE DATABASE \`$target\`"
gunzip -c "$dump" | mysql "$target"
end=$(date +%s)
echo "backup file      : s3://$BUCKET/$key"
echo "restored into    : $target"
echo "restore duration : $((end - start)) s (RTO target $RTO_MINUTES min = $((RTO_MINUTES * 60)) s)"
mysql -t -e "SELECT 'live' AS db, COUNT(*) AS items FROM \`$DB_NAME\`.items UNION ALL SELECT 'restored', COUNT(*) FROM \`$target\`.items"
mysql -t -e "SELECT id, title, created_at FROM \`$target\`.items ORDER BY id DESC LIMIT 5"
if [ "${KEEP_RESTORE:-no}" != "yes" ]; then
  mysql -e "DROP DATABASE \`$target\`"
  log "dropped $target after the check"
fi

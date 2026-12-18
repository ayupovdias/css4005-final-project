#!/bin/bash
set -euo pipefail
. /usr/local/sbin/platform-lib
if [ "$(mysql -u backup -N -B -e 'SELECT @@global.read_only')" != "0" ]; then
  log "read-only replica, backup skipped"
  exit 0
fi
stamp=$(date -u +%Y%m%dT%H%M%SZ)
work=$(mktemp -d /var/lib/dbbackup/run.XXXXXX)
trap 'rm -rf "$work"' EXIT
file="$work/$DB_NAME-$stamp.sql.gz"
mysqldump -u backup --single-transaction --quick --no-tablespaces --triggers --set-gtid-purged=OFF "$DB_NAME" | gzip -c >"$file"
aws s3 cp "$file" "s3://$BUCKET/backups/mysql/$DB_NAME-$stamp.sql.gz" --region "$REGION" --only-show-errors
log "uploaded s3://$BUCKET/backups/mysql/$DB_NAME-$stamp.sql.gz ($(stat -c %s "$file") bytes)"

#!/bin/bash
set -euo pipefail
. /usr/local/sbin/platform-lib
step=${1:?usage: mysql-rotate-app-rw add|discard}
case "$step" in
  add)
    password=$(aws secretsmanager get-secret-value --region "$REGION" --secret-id "$SECRET_DB_APP_RW" --version-stage AWSPENDING --query SecretString --output text)
    mysql <<SQL
ALTER USER 'app_rw'@'$APP_HOST' IDENTIFIED BY '$password' RETAIN CURRENT PASSWORD;
SQL
    log "app_rw now accepts the old and the new (AWSPENDING) password"
    ;;
  discard)
    mysql -e "ALTER USER 'app_rw'@'$APP_HOST' DISCARD OLD PASSWORD"
    log "old app_rw password discarded"
    ;;
  *)
    log "unknown step $step"
    exit 1
    ;;
esac

#!/bin/bash
set -euo pipefail
. /usr/local/sbin/platform-lib
source_ip=${1:?usage: mysql-make-replica SOURCE_IP}
password=$(secret "$SECRET_DB_REPL")
mysql -e "STOP REPLICA" 2>/dev/null || true
mysql <<SQL
CHANGE REPLICATION SOURCE TO SOURCE_HOST='$source_ip', SOURCE_PORT=3306, SOURCE_USER='repl', SOURCE_PASSWORD='$password', SOURCE_AUTO_POSITION=1, SOURCE_SSL=1, GET_SOURCE_PUBLIC_KEY=1, SOURCE_CONNECT_RETRY=10, SOURCE_RETRY_COUNT=8640;
START REPLICA;
SQL
mysql -e "SET PERSIST read_only = ON; SET PERSIST super_read_only = ON"
sleep 5
mysql -e 'SHOW REPLICA STATUS\G' | grep -E 'Source_Host|Replica_IO_Running:|Replica_SQL_Running:|Seconds_Behind_Source|Last_IO_Error:|Last_SQL_Error:' || true
log "this node now replicates from $source_ip"

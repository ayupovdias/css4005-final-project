#!/bin/bash
set -euo pipefail
. /usr/local/sbin/platform-lib
start=$(date +%s)
mysql -e "STOP REPLICA" 2>/dev/null || true
mysql -e "RESET REPLICA ALL"
mysql -e "SET PERSIST super_read_only = OFF; SET PERSIST read_only = OFF"
end=$(date +%s)
mysql -e "SELECT @@hostname AS host, @@read_only AS read_only, @@super_read_only AS super_read_only, @@gtid_executed AS gtid_executed\G"
log "promoted to primary in $((end - start)) s"

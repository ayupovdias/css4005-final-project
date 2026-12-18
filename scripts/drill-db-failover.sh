#!/bin/bash
. "$(dirname "$0")/lib.sh"
url=$(app_url)
primary=$(instance_by_role mysql-primary)
replica_ip=$(terraform -chdir="$ROOT/infra/live" output -json mysql_ips | jq -r .replica)
stamp=$(date -u +%Y%m%dT%H%M%SZ)
mkdir -p "$ROOT/evidence"
say "write a marker item before the failure"
marker=$(curl -sk -X POST "$url/api/items" -H 'content-type: application/json' \
  -d "{\"title\":\"failover marker $stamp\",\"description\":\"written before the primary was stopped\"}" | jq -r .id)
echo "marker item id: $marker"
sleep 5
say "replication before the drill"
on_role mysql-replica "mysql -e 'SHOW REPLICA STATUS\G' | grep -E 'Source_Host|Replica_IO_Running:|Replica_SQL_Running:|Seconds_Behind_Source'"
LOG="$ROOT/evidence/db-failover-$stamp-watch.log" "$ROOT/scripts/watch-site.sh" /readyz 900 &
watcher=$!
trap 'kill "$watcher" 2>/dev/null || true' EXIT
sleep 3
start=$(date +%s)
say "$(now) 1. stop the primary VM $primary (simulated failure)"
aws ec2 stop-instances --instance-ids "$primary" --query 'StoppingInstances[].CurrentState.Name' --output text
say "$(now) 2. promote the replica"
on_role mysql-replica /usr/local/sbin/mysql-promote
say "$(now) 3. point the app to the new primary $replica_ip (rolling restart)"
on_role k3s-server "/usr/local/sbin/platform-switch-db $replica_ip"
say "$(now) 4. wait until /readyz answers 200 through the ALB"
until [ "$(curl -k -s -o /dev/null -m 3 -w '%{http_code}' "$url/readyz")" = "200" ]; do
  sleep 2
done
end=$(date +%s)
say "$(now) recovered"
echo "measured recovery time: $((end - start)) s (RTO target 30 min = 1800 s)"
say "data check: the marker item must still exist (RPO)"
curl -sk "$url/api/items/$marker" | jq .
curl -sk "$url/info" | jq '{version, hostname, db_engine}'
sleep 20
kill "$watcher" 2>/dev/null || true
wait "$watcher" 2>/dev/null || true
echo "watch log: $ROOT/evidence/db-failover-$stamp-watch.log"
echo "failed requests: $(awk '$2 != "200"' "$ROOT/evidence/db-failover-$stamp-watch.log" | wc -l)"
echo "next step after the evidence: scripts/drill-db-failback.sh"

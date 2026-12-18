#!/bin/bash
. "$(dirname "$0")/lib.sh"
primary=$(instance_by_role mysql-primary)
ips=$(terraform -chdir="$ROOT/infra/live" output -json mysql_ips)
primary_ip=$(echo "$ips" | jq -r .primary)
replica_ip=$(echo "$ips" | jq -r .replica)
say "start the old primary VM $primary"
aws ec2 start-instances --instance-ids "$primary" --output text >/dev/null
aws ec2 wait instance-running --instance-ids "$primary"
until [ "$(aws ssm describe-instance-information --filters "Key=InstanceIds,Values=$primary" --query 'InstanceInformationList[0].PingStatus' --output text)" = "Online" ]; do
  sleep 10
done
say "make the old primary a replica of the current primary ($replica_ip)"
on_role mysql-primary "/usr/local/sbin/mysql-make-replica $replica_ip"
say "wait until it caught up"
until on_role mysql-primary "mysql -e 'SHOW REPLICA STATUS\G' | grep -q 'Seconds_Behind_Source: 0'" >/dev/null 2>&1; do
  sleep 5
done
say "switchover back: freeze writes, promote the original primary, re-point the app"
on_role mysql-replica "mysql -e 'SET GLOBAL super_read_only = ON'"
sleep 5
on_role mysql-primary /usr/local/sbin/mysql-promote
on_role mysql-replica "/usr/local/sbin/mysql-make-replica $primary_ip"
on_role k3s-server "/usr/local/sbin/platform-switch-db $primary_ip"
say "replication after failback"
on_role mysql-replica "mysql -e 'SHOW REPLICA STATUS\G' | grep -E 'Source_Host|Replica_IO_Running:|Replica_SQL_Running:|Seconds_Behind_Source'"

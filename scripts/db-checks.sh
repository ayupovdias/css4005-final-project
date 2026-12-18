#!/bin/bash
. "$(dirname "$0")/lib.sh"
url=$(app_url)
bucket=$(tf_out bucket_name)
say "roles: allowed and denied actions, run as a pod in the app tier"
on_role k3s-server /usr/local/sbin/platform-db-role-check
say "password policy enforced by MySQL validate_password"
on_role mysql-primary /usr/local/sbin/mysql-policy-check
say "same policy in the app checker"
curl -sk -X POST "$url/api/admin/check-password" -H 'content-type: application/json' -d '{"password":"thesis2026"}' | jq .
curl -sk -X POST "$url/api/admin/check-password" -H 'content-type: application/json' -d '{"password":"ThesisTopics2026Strong"}' | jq .
say "replication"
on_role mysql-replica "mysql -e 'SHOW REPLICA STATUS\G' | grep -E 'Source_Host|Replica_IO_Running:|Replica_SQL_Running:|Seconds_Behind_Source|Auto_Position|Source_SSL_Allowed'"
on_role mysql-primary "mysql -e 'SELECT @@hostname, @@server_id, @@read_only, @@gtid_mode'"
on_role mysql-replica "mysql -e 'SELECT @@hostname, @@server_id, @@read_only, @@super_read_only'"
say "logical backups in S3 (hourly, lifecycle expires them after the retention days)"
aws s3 ls "s3://$bucket/backups/mysql/" | tail -n 6
say "EBS snapshots of the data disks made by DLM"
aws ec2 describe-snapshots --owner-ids self --filters "Name=tag:Project,Values=$PREFIX" \
  --query 'sort_by(Snapshots,&StartTime)[-6:].{Id:SnapshotId,Volume:VolumeId,Start:StartTime,State:State,GiB:VolumeSize}' --output table
aws dlm get-lifecycle-policies --query 'Policies[].{Id:PolicyId,Description:Description,State:State}' --output table
say "the data disk is separate from the OS disk"
on_role mysql-primary "lsblk -o NAME,SIZE,TYPE,MOUNTPOINT,SERIAL; df -h / /var/lib/mysql"
say "services and timers"
on_role mysql-primary "systemctl status mysql --no-pager | head -n 6; systemctl list-timers 'mysql-*' --no-pager; ps -o user,comm -C mysqld"
say "listening ports on the primary"
on_role mysql-primary "ss -tulpn"

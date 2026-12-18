#!/bin/bash
. "$(dirname "$0")/lib.sh"
out="$ROOT/evidence/$(date -u +%Y%m%dT%H%M%SZ)"
mkdir -p "$out"
url=$(app_url)
bucket=$(tf_out bucket_name)
capture() {
  local name=$1
  shift
  echo "-> $name"
  { echo "\$ $*"; echo; "$@"; } >"$out/$name.txt" 2>&1 || true
}
capture 01-terraform-outputs terraform -chdir="$ROOT/infra/live" output
capture 02-app-info curl -sk "$url/info"
capture 03-app-readyz curl -sk -i "$url/readyz"
capture 04-nodes-by-zone on_role k3s-server "kubectl get nodes -o wide -L topology.kubernetes.io/zone,platform/role"
capture 05-pods-wide on_role k3s-server "kubectl get pods -A -o wide"
capture 06-hpa on_role k3s-server "kubectl -n thesis get hpa thesis-topics; kubectl -n thesis describe hpa thesis-topics | tail -n 20"
capture 07-deployment on_role k3s-server "kubectl -n thesis get deploy,rs,svc,ingress,pdb -o wide; kubectl -n thesis rollout history deployment/thesis-topics"
capture 08-secret-files on_role k3s-server "kubectl -n thesis exec deploy/thesis-topics -- sh -c 'id; ls -lnL /run/secrets/app'"
capture 09-k3s-service on_role k3s-server "systemctl status k3s --no-pager | head -n 8; systemctl list-timers 'platform-*' --no-pager; ss -tulpn"
capture 10-agent-service on_role k3s-agent "systemctl status k3s-agent --no-pager | head -n 8; ss -tulpn"
capture 11-mysql-service on_role mysql-primary "systemctl status mysql --no-pager | head -n 8; ps -o user,comm -C mysqld; ss -tulpn; lsblk -o NAME,SIZE,MOUNTPOINT; df -h / /var/lib/mysql"
capture 12-replication on_role mysql-replica "mysql -e 'SHOW REPLICA STATUS\G'"
capture 13-bucket-settings sh -c "aws s3api get-bucket-versioning --bucket $bucket; aws s3api get-bucket-encryption --bucket $bucket; aws s3api get-public-access-block --bucket $bucket; aws s3api get-bucket-lifecycle-configuration --bucket $bucket"
capture 14-backups aws s3 ls "s3://$bucket/backups/mysql/"
capture 15-snapshots aws ec2 describe-snapshots --owner-ids self --filters "Name=tag:Project,Values=$PREFIX" --query 'sort_by(Snapshots,&StartTime)[].{Id:SnapshotId,Volume:VolumeId,Start:StartTime,State:State}' --output table
capture 16-dlm-policy sh -c "aws dlm get-lifecycle-policies --output table; for id in \$(aws dlm get-lifecycle-policies --query 'Policies[].PolicyId' --output text); do aws dlm get-lifecycle-policy --policy-id \$id --query 'Policy.PolicyDetails.Schedules' --output json; done"
capture 17-secrets aws secretsmanager list-secrets --filters "Key=name,Values=$PREFIX/" --query 'SecretList[].{Name:Name,LastChanged:LastChangedDate}' --output table
capture 18-iam-roles sh -c "for r in k3s-server k3s-agent mysql nat github-ci dlm; do echo \"## $PREFIX-\$r\"; aws iam list-attached-role-policies --role-name $PREFIX-\$r --output table; for p in \$(aws iam list-role-policies --role-name $PREFIX-\$r --query 'PolicyNames[]' --output text); do aws iam get-role-policy --role-name $PREFIX-\$r --policy-name \$p --query PolicyDocument --output json; done; done"
capture 19-alarms aws cloudwatch describe-alarms --alarm-name-prefix "$PREFIX" --query 'MetricAlarms[].{Name:AlarmName,State:StateValue,Metric:MetricName,Threshold:Threshold,Period:Period}' --output table
capture 20-budget aws budgets describe-budget --account-id "$(aws sts get-caller-identity --query Account --output text)" --budget-name "$PREFIX-monthly"
capture 21-ecr-images aws ecr describe-images --repository-name "$PREFIX/thesis-topics" --query 'sort_by(imageDetails,&imagePushedAt)[-5:].{Tag:imageTags[0],Pushed:imagePushedAt,Scan:imageScanStatus.status,Findings:imageScanFindingsSummary.findingSeverityCounts}' --output json
capture 22-load-balancer sh -c "aws elbv2 describe-load-balancers --names $PREFIX-alb --query 'LoadBalancers[].{DNS:DNSName,AZs:AvailabilityZones[].ZoneName}' --output json; aws elbv2 describe-target-health --target-group-arn \$(aws elbv2 describe-target-groups --names $PREFIX-tg-web --query 'TargetGroups[0].TargetGroupArn' --output text) --output table"
capture 23-tls curl -skv -o /dev/null "$url/healthz"
echo "evidence saved in $out"

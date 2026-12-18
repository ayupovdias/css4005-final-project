#!/bin/bash
. "$(dirname "$0")/lib.sh"
zone=${1:-us-east-1a}
asg=$(tf_out agents_asg_name)
subnets=$(aws ec2 describe-subnets --filters "Name=tag:Project,Values=$PREFIX" "Name=tag:Tier,Values=app" --query 'Subnets[].[AvailabilityZone,SubnetId]' --output text)
keep=$(echo "$subnets" | awk -v z="$zone" '$1 != z {print $2}' | paste -sd, -)
all=$(echo "$subnets" | awk '{print $2}' | paste -sd, -)
if [ "${2:-}" = "--restore" ]; then
  say "restore: both app subnets back in the agent group, uncordon $zone"
  aws autoscaling update-auto-scaling-group --auto-scaling-group-name "$asg" --vpc-zone-identifier "$all"
  kube "uncordon -l topology.kubernetes.io/zone=$zone"
  kube "get nodes -L topology.kubernetes.io/zone"
  exit 0
fi
stamp=$(date -u +%Y%m%dT%H%M%SZ)
mkdir -p "$ROOT/evidence"
say "before"
kube "get nodes -L topology.kubernetes.io/zone"
kube "get pods -n thesis -o wide"
LOG="$ROOT/evidence/zone-drill-$stamp-watch.log" "$ROOT/scripts/watch-site.sh" /api/items 900 &
watcher=$!
trap 'kill "$watcher" 2>/dev/null || true' EXIT
sleep 3
say "$(now) take $zone out: cordon and drain every node in it"
kube "cordon -l topology.kubernetes.io/zone=$zone"
kube "drain -l topology.kubernetes.io/zone=$zone --ignore-daemonsets --delete-emptydir-data --timeout=300s"
say "$(now) remove the $zone subnet from the agent group"
aws autoscaling update-auto-scaling-group --auto-scaling-group-name "$asg" --vpc-zone-identifier "$keep"
sleep 60
say "$(now) after"
kube "get nodes -L topology.kubernetes.io/zone"
kube "get pods -n thesis -o wide"
aws autoscaling describe-scaling-activities --auto-scaling-group-name "$asg" --max-items 4 --query 'Activities[].[StartTime,StatusCode,Description]' --output table
sleep 240
kube "get nodes -L topology.kubernetes.io/zone"
kill "$watcher" 2>/dev/null || true
wait "$watcher" 2>/dev/null || true
echo "user-visible impact, failed requests: $(awk '$2 != "200"' "$ROOT/evidence/zone-drill-$stamp-watch.log" | wc -l) of $(wc -l <"$ROOT/evidence/zone-drill-$stamp-watch.log")"
echo "undo with: scripts/drill-zone.sh $zone --restore"

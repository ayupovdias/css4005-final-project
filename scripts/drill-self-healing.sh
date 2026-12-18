#!/bin/bash
. "$(dirname "$0")/lib.sh"
asg=$(tf_out agents_asg_name)
stamp=$(date -u +%Y%m%dT%H%M%SZ)
mkdir -p "$ROOT/evidence"
LOG="$ROOT/evidence/self-healing-$stamp-watch.log" "$ROOT/scripts/watch-site.sh" /api/items 600 &
watcher=$!
trap 'kill "$watcher" 2>/dev/null || true' EXIT
sleep 3
say "$(now) kill one app pod"
pod=$(on_role k3s-server "kubectl -n thesis get pods -l app.kubernetes.io/name=thesis-topics -o name | head -n 1")
kube "-n thesis delete $pod --wait=false"
sleep 20
kube "-n thesis get pods -o wide"
say "$(now) terminate one agent VM, the group must replace it"
agent=$(instance_by_role k3s-agent)
aws autoscaling terminate-instance-in-auto-scaling-group --instance-id "$agent" --no-should-decrement-desired-capacity \
  --query 'Activity.Description' --output text
sleep 240
aws autoscaling describe-scaling-activities --auto-scaling-group-name "$asg" --max-items 3 --query 'Activities[].[StartTime,StatusCode,Description]' --output table
kube "get nodes -L topology.kubernetes.io/zone"
kube "-n thesis get pods -o wide"
kill "$watcher" 2>/dev/null || true
wait "$watcher" 2>/dev/null || true
echo "failed requests during the demo: $(awk '$2 != "200"' "$ROOT/evidence/self-healing-$stamp-watch.log" | wc -l)"

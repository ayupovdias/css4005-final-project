#!/bin/bash
. "$(dirname "$0")/lib.sh"
duration=${1:-600}
asg=$(tf_out agents_asg_name)
end=$(($(date +%s) + duration))
while [ "$(date +%s)" -lt "$end" ]; do
  echo "===== $(now)"
  on_role k3s-server "kubectl -n thesis get hpa thesis-topics --no-headers; kubectl -n thesis get pods -o wide --no-headers | awk '{print \$1, \$3, \$7}'; kubectl get nodes -L topology.kubernetes.io/zone --no-headers" || true
  aws autoscaling describe-auto-scaling-groups --auto-scaling-group-names "$asg" \
    --query 'AutoScalingGroups[0].[DesiredCapacity,length(Instances)]' --output text | awk '{print "asg desired=" $1 " instances=" $2}'
  sleep 30
done

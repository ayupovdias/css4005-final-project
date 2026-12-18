#!/bin/bash
set -euo pipefail
. /usr/local/sbin/platform-lib
dims="[{\"Name\":\"InstanceId\",\"Value\":\"$INSTANCE_ID\"}]"
threads=$(mysql -u monitor -N -B -e "SHOW GLOBAL STATUS LIKE 'Threads_connected'" | awk '{print $2}')
data="[{\"MetricName\":\"ThreadsConnected\",\"Dimensions\":$dims,\"Value\":${threads:-0},\"Unit\":\"Count\"}"
status=$(mysql -u monitor -e 'SHOW REPLICA STATUS\G' 2>/dev/null || true)
if [ -n "$status" ]; then
  lag=$(printf '%s\n' "$status" | awk -F': ' '/Seconds_Behind_Source:/ {print $2}')
  case "$lag" in
    '' | NULL) lag=99999 ;;
  esac
  data="$data,{\"MetricName\":\"ReplicationLagSeconds\",\"Dimensions\":$dims,\"Value\":$lag,\"Unit\":\"Seconds\"}"
fi
aws cloudwatch put-metric-data --region "$REGION" --namespace "$METRICS_NAMESPACE" --metric-data "$data]"

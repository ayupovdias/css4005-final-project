#!/bin/bash
set -euo pipefail
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
PREFIX=${PREFIX:-ci-dias-ayupov-0097}
REGION=${AWS_REGION:-${AWS_DEFAULT_REGION:-us-east-1}}
export AWS_REGION=$REGION
export AWS_PAGER=""

say() {
  printf '\n== %s\n' "$*"
}

now() {
  date -u +%Y-%m-%dT%H:%M:%SZ
}

tf_out() {
  terraform -chdir="$ROOT/infra/live" output -raw "$1"
}

instance_by_role() {
  aws ec2 describe-instances \
    --filters "Name=tag:Project,Values=$PREFIX" "Name=tag:Role,Values=$1" "Name=instance-state-name,Values=running,stopped,pending,stopping" \
    --query 'Reservations[].Instances[].InstanceId' --output text | tr '\t' '\n' | head -n 1
}

app_url() {
  echo "https://$(tf_out alb_dns_name)"
}

ssm_run() {
  local instance=$1
  shift
  local command="$*" parameters id status err
  parameters=$(jq -n --arg c "$command" '{commands: [$c], executionTimeout: ["1800"]}')
  id=$(aws ssm send-command --instance-ids "$instance" --document-name AWS-RunShellScript \
    --comment "${command:0:90}" --parameters "$parameters" --query Command.CommandId --output text)
  status=Pending
  while :; do
    sleep 3
    status=$(aws ssm get-command-invocation --command-id "$id" --instance-id "$instance" --query Status --output text 2>/dev/null || echo Pending)
    case "$status" in
      Pending | InProgress | Delayed) ;;
      *) break ;;
    esac
  done
  aws ssm get-command-invocation --command-id "$id" --instance-id "$instance" --query StandardOutputContent --output text
  err=$(aws ssm get-command-invocation --command-id "$id" --instance-id "$instance" --query StandardErrorContent --output text)
  if [ -n "$err" ] && [ "$err" != "None" ]; then
    echo "$err" >&2
  fi
  [ "$status" = "Success" ]
}

on_role() {
  local role=$1
  shift
  local instance
  instance=$(instance_by_role "$role")
  if [ -z "$instance" ] || [ "$instance" = "None" ]; then
    echo "no instance with Role=$role and Project=$PREFIX" >&2
    return 1
  fi
  ssm_run "$instance" "$@"
}

kube() {
  on_role k3s-server "kubectl $*"
}

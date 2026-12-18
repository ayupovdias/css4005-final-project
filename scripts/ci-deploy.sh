#!/bin/bash
set -euo pipefail
mode=${1:?usage: ci-deploy.sh deploy|rollback TAG}
tag=${2:?usage: ci-deploy.sh deploy|rollback TAG}
: "${PREFIX:?PREFIX is required}" "${AWS_REGION:?AWS_REGION is required}"
if [[ ! "$tag" =~ ^([0-9a-f]{7,40}|previous)$ ]]; then
  echo "::error::invalid tag $tag"
  exit 1
fi
instance=$(aws ec2 describe-instances --region "$AWS_REGION" \
  --filters "Name=tag:Project,Values=$PREFIX" "Name=tag:Role,Values=k3s-server" "Name=instance-state-name,Values=running" \
  --query 'Reservations[].Instances[].InstanceId' --output text)
if [ -z "$instance" ] || [ "$instance" = "None" ]; then
  echo "::warning::no running k3s server for $PREFIX (platform is torn down), nothing to deploy"
  exit 0
fi
account=$(aws sts get-caller-identity --query Account --output text)
bucket="$PREFIX-data-$account"
case "$mode" in
  deploy)
    aws s3 cp k8s/app "s3://$bucket/k8s/releases/$tag/" --recursive --only-show-errors --region "$AWS_REGION"
    command="/usr/local/sbin/platform-deploy $tag k8s/releases/$tag"
    ;;
  rollback)
    command="/usr/local/sbin/platform-rollback $tag"
    ;;
  *)
    echo "::error::unknown mode $mode"
    exit 1
    ;;
esac
parameters=$(jq -n --arg c "$command" '{commands: [$c], executionTimeout: ["900"]}')
command_id=$(aws ssm send-command --region "$AWS_REGION" --instance-ids "$instance" \
  --document-name AWS-RunShellScript --comment "$mode $tag" --parameters "$parameters" \
  --query Command.CommandId --output text)
echo "SSM command $command_id on $instance: $command"
status=Pending
for _ in $(seq 1 180); do
  sleep 5
  status=$(aws ssm get-command-invocation --region "$AWS_REGION" --command-id "$command_id" --instance-id "$instance" --query Status --output text 2>/dev/null || echo Pending)
  case "$status" in
    Pending | InProgress | Delayed) continue ;;
    *) break ;;
  esac
done
aws ssm get-command-invocation --region "$AWS_REGION" --command-id "$command_id" --instance-id "$instance" --query StandardOutputContent --output text
aws ssm get-command-invocation --region "$AWS_REGION" --command-id "$command_id" --instance-id "$instance" --query StandardErrorContent --output text >&2
if [ "$status" != "Success" ]; then
  echo "::error::$mode $tag finished with status $status"
  exit 1
fi
echo "$mode $tag finished: $status"

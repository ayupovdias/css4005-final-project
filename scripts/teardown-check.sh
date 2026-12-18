#!/bin/bash
. "$(dirname "$0")/lib.sh"
say "resources still tagged Project=$PREFIX in $REGION"
aws resourcegroupstaggingapi get-resources --tag-filters "Key=Project,Values=$PREFIX" --query 'ResourceTagMappingList[].ResourceARN' --output table
say "EC2 instances, volumes and snapshots"
aws ec2 describe-instances --filters "Name=tag:Project,Values=$PREFIX" "Name=instance-state-name,Values=pending,running,stopping,stopped" --query 'Reservations[].Instances[].InstanceId' --output text
aws ec2 describe-volumes --filters "Name=tag:Project,Values=$PREFIX" --query 'Volumes[].VolumeId' --output text
snapshots=$(aws ec2 describe-snapshots --owner-ids self --filters "Name=tag:Project,Values=$PREFIX" --query 'Snapshots[].SnapshotId' --output text)
echo "snapshots: ${snapshots:-none}"
if [ "${1:-}" = "--delete-snapshots" ] && [ -n "$snapshots" ]; then
  for snapshot in $snapshots; do
    aws ec2 delete-snapshot --snapshot-id "$snapshot"
    echo "deleted $snapshot"
  done
fi
say "buckets and repositories"
aws s3api list-buckets --query "Buckets[?starts_with(Name, '$PREFIX')].Name" --output text
aws ecr describe-repositories --query "repositories[?starts_with(repositoryName, '$PREFIX')].repositoryName" --output text

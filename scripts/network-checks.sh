#!/bin/bash
. "$(dirname "$0")/lib.sh"
primary_ip=$(terraform -chdir="$ROOT/infra/live" output -json mysql_ips | jq -r .primary)
say "MySQL port from the public tier (NAT instance in the public subnet): must be blocked"
on_role nat "timeout 5 bash -c '</dev/tcp/$primary_ip/3306' && echo 'OPEN (unexpected)' || echo 'BLOCKED: connection timed out'"
say "MySQL port from the app tier (k3s server): must be open"
on_role k3s-server "timeout 5 bash -c '</dev/tcp/$primary_ip/3306' && echo 'OPEN' || echo 'BLOCKED (unexpected)'"
say "MySQL VMs have no public IP, so the internet cannot reach them"
aws ec2 describe-instances --filters "Name=tag:Project,Values=$PREFIX" \
  --query 'Reservations[].Instances[].{Name:Tags[?Key==`Name`]|[0].Value,Private:PrivateIpAddress,Public:PublicIpAddress,Zone:Placement.AvailabilityZone}' --output table
say "subnets"
aws ec2 describe-subnets --filters "Name=tag:Project,Values=$PREFIX" \
  --query 'sort_by(Subnets,&CidrBlock)[].{Name:Tags[?Key==`Name`]|[0].Value,Cidr:CidrBlock,Zone:AvailabilityZone,PublicIp:MapPublicIpOnLaunch}' --output table
say "route tables"
aws ec2 describe-route-tables --filters "Name=tag:Project,Values=$PREFIX" \
  --query 'RouteTables[].{Name:Tags[?Key==`Name`]|[0].Value,Routes:Routes[].[DestinationCidrBlock,DestinationPrefixListId,GatewayId,NetworkInterfaceId,NatGatewayId]}' --output json
say "security group rules"
for sg in $(aws ec2 describe-security-groups --filters "Name=tag:Project,Values=$PREFIX" --query 'SecurityGroups[].GroupId' --output text); do
  aws ec2 describe-security-group-rules --filters "Name=group-id,Values=$sg" \
    --query 'SecurityGroupRules[].{Group:GroupId,Egress:IsEgress,Proto:IpProtocol,From:FromPort,To:ToPort,Cidr:CidrIpv4,SourceSG:ReferencedGroupInfo.GroupId,Why:Description}' --output table
done
say "network ACL of the db subnets"
aws ec2 describe-network-acls --filters "Name=tag:Project,Values=$PREFIX" \
  --query 'NetworkAcls[].Entries[].{Rule:RuleNumber,Egress:Egress,Action:RuleAction,Proto:Protocol,Cidr:CidrBlock,From:PortRange.From,To:PortRange.To}' --output table

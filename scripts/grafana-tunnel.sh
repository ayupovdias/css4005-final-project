#!/bin/bash
. "$(dirname "$0")/lib.sh"
server=$(instance_by_role k3s-server)
server_ip=$(tf_out k3s_server_ip)
echo "Open http://localhost:3000 and log in as admin."
echo "Password: aws secretsmanager get-secret-value --secret-id $PREFIX/grafana/admin --query SecretString --output text"
exec aws ssm start-session --target "$server" --document-name AWS-StartPortForwardingSessionToRemoteHost \
  --parameters "host=$server_ip,portNumber=30300,localPortNumber=3000"

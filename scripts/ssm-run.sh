#!/bin/bash
. "$(dirname "$0")/lib.sh"
role=${1:?usage: ssm-run.sh ROLE COMMAND (roles: k3s-server, k3s-agent, mysql-primary, mysql-replica, nat)}
shift
on_role "$role" "$@"

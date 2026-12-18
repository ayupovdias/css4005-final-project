#!/bin/bash
. "$(dirname "$0")/lib.sh"
role=${1:?usage: shell.sh ROLE}
instance=$(instance_by_role "$role")
exec aws ssm start-session --target "$instance"

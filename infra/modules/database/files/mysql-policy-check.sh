#!/bin/bash
set -euo pipefail
. /usr/local/sbin/platform-lib
echo "== validate_password settings on $(hostname)"
mysql -t -e "SHOW VARIABLES LIKE 'validate_password.%'"
echo "== password strength of a weak and a strong candidate"
mysql -t -e "SELECT VALIDATE_PASSWORD_STRENGTH('thesis2026') AS weak_score, VALIDATE_PASSWORD_STRENGTH('ThesisTopics2026Strong') AS strong_score"
echo "== try to create a user with the weak password thesis2026"
if mysql -e "SET SESSION sql_log_bin = 0; CREATE USER 'policy_probe'@'localhost' IDENTIFIED BY 'thesis2026'"; then
  mysql -e "SET SESSION sql_log_bin = 0; DROP USER IF EXISTS 'policy_probe'@'localhost'"
  echo "UNEXPECTED: weak password accepted"
  exit 1
fi
echo "weak password rejected by validate_password, as expected"

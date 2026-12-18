#!/bin/bash
. "$(dirname "$0")/lib.sh"
say "run a logical backup now, then restore the newest backup into a fresh database"
on_role mysql-primary "systemctl start mysql-backup.service && journalctl -u mysql-backup.service -n 3 --no-pager"
on_role mysql-primary "/usr/local/sbin/mysql-restore-test"

#!/bin/bash
set -euo pipefail
. /usr/local/sbin/platform-lib
export DEBIAN_FRONTEND=noninteractive

apt_get() {
  apt-get -o DPkg::Lock::Timeout=600 -o Acquire::Retries=5 -y "$@"
}

time_sync() {
  mkdir -p /etc/chrony/sources.d
  printf 'server 169.254.169.123 prefer iburst minpoll 4 maxpoll 4\n' >/etc/chrony/sources.d/aws.sources
  systemctl restart chrony 2>/dev/null || true
}

wait_for_internet() {
  local attempt
  for attempt in $(seq 1 90); do
    if curl -sS -m 5 -o /dev/null "https://sts.$REGION.amazonaws.com/"; then
      return 0
    fi
    sleep 10
  done
  log "no internet access through the NAT"
  return 1
}

install_packages() {
  apt_get update
  apt_get install unzip jq curl ca-certificates gzip unattended-upgrades
}

install_awscli() {
  if command -v aws >/dev/null 2>&1; then
    return 0
  fi
  curl -fsSL --retry 5 "https://awscli.amazonaws.com/awscli-exe-linux-$(uname -m).zip" -o /tmp/awscliv2.zip
  rm -rf /tmp/awscli
  unzip -q -o /tmp/awscliv2.zip -d /tmp/awscli
  /tmp/awscli/aws/install --update
  rm -rf /tmp/awscli /tmp/awscliv2.zip
}

add_swap() {
  if [ ! -f /swapfile ]; then
    fallocate -l 1G /swapfile
    chmod 0600 /swapfile
    mkswap /swapfile >/dev/null
    echo '/swapfile none swap sw 0 0' >>/etc/fstab
  fi
  swapon -a || true
}

find_data_device() {
  local serial attempt dev
  serial=$(printf '%s' "$DATA_VOLUME_ID" | tr -d '-')
  for attempt in $(seq 1 120); do
    dev=$(lsblk -dnpo NAME,SERIAL | awk -v s="$serial" '$2 == s {print $1}')
    if [ -z "$dev" ] && [ -e "/dev/disk/by-id/nvme-Amazon_Elastic_Block_Store_$serial" ]; then
      dev=$(readlink -f "/dev/disk/by-id/nvme-Amazon_Elastic_Block_Store_$serial")
    fi
    if [ -n "$dev" ]; then
      echo "$dev"
      return 0
    fi
    sleep 5
  done
  return 1
}

mount_data_volume() {
  local dev uuid
  dev=$(find_data_device) || { log "data volume $DATA_VOLUME_ID is not attached"; return 1; }
  if ! blkid "$dev" >/dev/null 2>&1; then
    log "formatting $dev"
    mkfs.ext4 -q -L mysqldata "$dev"
  fi
  uuid=$(blkid -s UUID -o value "$dev")
  mkdir -p /var/lib/mysql
  if ! grep -q "UUID=$uuid" /etc/fstab; then
    echo "UUID=$uuid /var/lib/mysql ext4 defaults,nofail,noatime 0 2" >>/etc/fstab
  fi
  systemctl daemon-reload
  mountpoint -q /var/lib/mysql || mount /var/lib/mysql
  rmdir /var/lib/mysql/lost+found 2>/dev/null || true
}

write_mysql_config() {
  mkdir -p /etc/mysql/mysql.conf.d
  render /opt/platform/mysql.cnf >/etc/mysql/mysql.conf.d/zz-platform.cnf
  chmod 0644 /etc/mysql/mysql.conf.d/zz-platform.cnf
}

install_mysql() {
  local attempt
  if ! dpkg -s mysql-server >/dev/null 2>&1; then
    apt_get install mysql-server
  fi
  if [ ! -d /var/lib/mysql/mysql ]; then
    log "initializing an empty data directory"
    systemctl stop mysql || true
    chown mysql:mysql /var/lib/mysql
    chmod 0750 /var/lib/mysql
    mysqld --initialize-insecure --user=mysql --datadir=/var/lib/mysql
  fi
  chown mysql:mysql /var/lib/mysql
  systemctl enable mysql
  systemctl restart mysql
  for attempt in $(seq 1 60); do
    if mysqladmin ping --silent >/dev/null 2>&1; then
      return 0
    fi
    sleep 2
  done
  log "mysqld did not start"
  return 1
}

configure_local() {
  local plugin component
  plugin=$(mysql -N -B -e "SELECT COUNT(*) FROM information_schema.PLUGINS WHERE PLUGIN_NAME = 'auth_socket' AND PLUGIN_STATUS = 'ACTIVE'")
  if [ "$plugin" = "0" ]; then
    mysql -e "INSTALL PLUGIN auth_socket SONAME 'auth_socket.so'"
  fi
  mysql -e "SET SESSION sql_log_bin = 0; ALTER USER 'root'@'localhost' IDENTIFIED WITH auth_socket"
  component=$(mysql -N -B -e "SELECT COUNT(*) FROM mysql.component WHERE component_urn = 'file://component_validate_password'")
  if [ "$component" = "0" ]; then
    mysql -e "SET SESSION sql_log_bin = 0; INSTALL COMPONENT 'file://component_validate_password'"
  fi
  render /opt/platform/sql/policy.sql | mysql
}

setup_service_users() {
  id dbbackup >/dev/null 2>&1 || useradd --system --home-dir /var/lib/dbbackup --create-home --shell /usr/sbin/nologin dbbackup
  id dbmonitor >/dev/null 2>&1 || useradd --system --home-dir /var/lib/dbmonitor --create-home --shell /usr/sbin/nologin dbmonitor
  chmod 0750 /var/lib/dbbackup /var/lib/dbmonitor
}

bootstrap_primary() {
  local users cnf
  users=$(mysql -N -B -e "SELECT COUNT(*) FROM mysql.user WHERE user = 'app_rw'")
  if [ "$users" != "0" ]; then
    log "database users already exist"
    return 0
  fi
  ADMIN_PASSWORD=$(secret "$SECRET_DB_ADMIN")
  APP_RW_PASSWORD=$(secret "$SECRET_DB_APP_RW")
  APP_RO_PASSWORD=$(secret "$SECRET_DB_APP_RO")
  REPL_PASSWORD=$(secret "$SECRET_DB_REPL")
  mysql -e "RESET MASTER"
  render /opt/platform/sql/roles.sql | mysql
  cnf=$(mktemp)
  chmod 0600 "$cnf"
  printf '[client]\nuser=admin\npassword=%s\n' "$ADMIN_PASSWORD" >"$cnf"
  render /opt/platform/sql/schema.sql | mysql --defaults-extra-file="$cnf" "$DB_NAME"
  rm -f "$cnf"
  unset ADMIN_PASSWORD APP_RW_PASSWORD APP_RO_PASSWORD REPL_PASSWORD
  log "database $DB_NAME, roles and schema created"
}

wait_for_primary() {
  local attempt password
  password=$(secret "$SECRET_DB_REPL")
  for attempt in $(seq 1 180); do
    if MYSQL_PWD="$password" mysql -h "$PRIMARY_IP" -u repl --ssl-mode=REQUIRED -N -B -e "SELECT 1" >/dev/null 2>&1; then
      return 0
    fi
    sleep 10
  done
  log "primary $PRIMARY_IP does not accept the repl user"
  return 1
}

bootstrap_replica() {
  if [ -n "$(mysql -N -B -e 'SHOW REPLICA STATUS')" ]; then
    log "replication already configured"
    return 0
  fi
  wait_for_primary
  mysql -e "RESET MASTER"
  /usr/local/sbin/mysql-make-replica "$PRIMARY_IP"
}

install_timers() {
  render /opt/platform/units/mysql-backup.service >/etc/systemd/system/mysql-backup.service
  render /opt/platform/units/mysql-backup.timer >/etc/systemd/system/mysql-backup.timer
  render /opt/platform/units/mysql-metrics.service >/etc/systemd/system/mysql-metrics.service
  render /opt/platform/units/mysql-metrics.timer >/etc/systemd/system/mysql-metrics.timer
  systemctl daemon-reload
  systemctl enable --now mysql-backup.timer mysql-metrics.timer
}

install_cwagent() {
  if [ ! -x /opt/aws/amazon-cloudwatch-agent/bin/amazon-cloudwatch-agent-ctl ]; then
    curl -fsSL --retry 5 https://amazoncloudwatch-agent.s3.amazonaws.com/ubuntu/amd64/latest/amazon-cloudwatch-agent.deb -o /tmp/cwagent.deb
    dpkg -i -E /tmp/cwagent.deb
    rm -f /tmp/cwagent.deb
  fi
  usermod -aG adm cwagent
  render /opt/platform/cwagent.json >/opt/aws/amazon-cloudwatch-agent/etc/platform.json
  /opt/aws/amazon-cloudwatch-agent/bin/amazon-cloudwatch-agent-ctl -a fetch-config -m ec2 -s -c file:/opt/aws/amazon-cloudwatch-agent/etc/platform.json
}

harden() {
  cat >/etc/apt/apt.conf.d/20auto-upgrades <<'APT'
APT::Periodic::Update-Package-Lists "1";
APT::Periodic::Unattended-Upgrade "1";
APT
  cat >/etc/apt/apt.conf.d/51platform-unattended-upgrades <<'APT'
Unattended-Upgrade::Package-Blacklist {
    "mysql-";
};
APT
  systemctl disable --now ssh.socket ssh.service 2>/dev/null || true
}

main() {
  time_sync
  wait_for_internet
  install_packages
  install_awscli
  instance_id=$(imds instance-id)
  set_env INSTANCE_ID "$instance_id"
  if [ "$PASSWORD_REQUIRE_SYMBOL" = "true" ]; then
    SPECIAL_COUNT=1
  else
    SPECIAL_COUNT=0
  fi
  add_swap
  mount_data_volume
  write_mysql_config
  install_mysql
  configure_local
  setup_service_users
  if [ "$ROLE" = "primary" ]; then
    bootstrap_primary
  else
    bootstrap_replica
  fi
  install_timers
  install_cwagent
  harden
  touch /var/lib/platform-bootstrap.done
  log "bootstrap finished, role $ROLE"
}

main "$@"

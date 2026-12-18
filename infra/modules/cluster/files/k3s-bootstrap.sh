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
  apt_get install unzip jq curl ca-certificates unattended-upgrades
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

wait_for_node() {
  local attempt
  for attempt in $(seq 1 120); do
    if kubectl get node "$(hostname)" --no-headers 2>/dev/null | awk '{print $2}' | grep -qx Ready; then
      return 0
    fi
    sleep 5
  done
  log "node $(hostname) is not Ready"
  return 1
}

install_k3s_server() {
  local version
  if ! command -v k3s >/dev/null 2>&1; then
    INSTALL_K3S_CHANNEL="$K3S_CHANNEL" sh /opt/platform/k3s-install.sh server \
      --token-file /etc/rancher/k3s/token \
      --node-ip "$PRIVATE_IP" \
      --advertise-address "$PRIVATE_IP" \
      --tls-san "$PRIVATE_IP" \
      --node-label "topology.kubernetes.io/region=$REGION" \
      --node-label "topology.kubernetes.io/zone=$AZ" \
      --node-label "platform/role=server" \
      --node-taint "CriticalAddonsOnly=true:NoExecute" \
      --kubelet-arg "provider-id=aws:///$AZ/$INSTANCE_ID" \
      --write-kubeconfig-mode 0600 \
      --secrets-encryption
  fi
  wait_for_node
  version=$(k3s --version | awk 'NR == 1 {print $3}')
  aws ssm put-parameter --region "$REGION" --name "$PARAM_K3S_VERSION" --type String --value "$version" --overwrite >/dev/null
  log "k3s server $version is ready"
}

install_k3s_agent() {
  local attempt version
  version=pending
  for attempt in $(seq 1 120); do
    if timeout 3 bash -c "</dev/tcp/$SERVER_IP/6443" 2>/dev/null; then
      version=$(param "$PARAM_K3S_VERSION" 2>/dev/null || echo pending)
      if [ "$version" != "pending" ]; then
        break
      fi
    fi
    sleep 10
  done
  if [ "$version" = "pending" ]; then
    log "k3s server $SERVER_IP is not ready"
    return 1
  fi
  if ! command -v k3s >/dev/null 2>&1; then
    INSTALL_K3S_VERSION="$version" K3S_URL="https://$SERVER_IP:6443" sh /opt/platform/k3s-install.sh agent \
      --token-file /etc/rancher/k3s/token \
      --node-ip "$PRIVATE_IP" \
      --node-label "topology.kubernetes.io/region=$REGION" \
      --node-label "topology.kubernetes.io/zone=$AZ" \
      --node-label "platform/role=agent" \
      --kubelet-arg "provider-id=aws:///$AZ/$INSTANCE_ID"
  fi
  log "k3s agent $version joined $SERVER_IP"
}

wait_for_crd() {
  local attempt
  for attempt in $(seq 1 60); do
    if kubectl get crd "$1" >/dev/null 2>&1; then
      kubectl wait --for condition=established --timeout=120s "crd/$1" >/dev/null
      return 0
    fi
    sleep 5
  done
  log "CRD $1 is missing"
  return 1
}

wait_for_agents() {
  local attempt ready
  for attempt in $(seq 1 90); do
    ready=$(kubectl get nodes -l platform/role=agent --no-headers 2>/dev/null | awk '$2 == "Ready"' | wc -l)
    if [ "$ready" -ge 1 ]; then
      return 0
    fi
    sleep 10
  done
  log "no k3s agent is Ready yet"
  return 1
}

setup_platform() {
  local unit
  install -d -m 0755 /var/lib/platform /opt/platform/k8s
  for unit in /opt/platform/units/*; do
    install -m 0644 "$unit" /etc/systemd/system/
  done
  systemctl daemon-reload
  wait_for_crd helmcharts.helm.cattle.io
  wait_for_crd helmchartconfigs.helm.cattle.io
  /usr/local/sbin/platform-sync-secrets
  /usr/local/sbin/platform-ecr-secret
  /usr/local/sbin/platform-apply
  systemctl enable --now platform-sync-secrets.timer platform-ecr-secret.timer platform-node-cleanup.timer
  wait_for_agents || true
  /usr/local/sbin/platform-initial-deploy || log "initial deploy did not finish, the CI pipeline will deploy the app"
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
  systemctl disable --now ssh.socket ssh.service 2>/dev/null || true
}

main() {
  local instance_id zone address token
  time_sync
  wait_for_internet
  install_packages
  install_awscli
  instance_id=$(imds instance-id)
  zone=$(imds placement/availability-zone)
  address=$(imds local-ipv4)
  set_env INSTANCE_ID "$instance_id"
  set_env AZ "$zone"
  set_env PRIVATE_IP "$address"
  install -d -m 0700 /etc/rancher/k3s
  token=$(secret "$SECRET_K3S_TOKEN")
  (umask 077 && printf '%s' "$token" >/etc/rancher/k3s/token)
  unset token
  curl -sfL --retry 5 https://get.k3s.io -o /opt/platform/k3s-install.sh
  if [ "$NODE_ROLE" = "server" ]; then
    install_k3s_server
    setup_platform
  else
    install_k3s_agent
  fi
  install_cwagent
  harden
  touch /var/lib/platform-bootstrap.done
  log "bootstrap finished, role $NODE_ROLE"
}

main "$@"

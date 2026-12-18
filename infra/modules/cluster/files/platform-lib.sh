#!/bin/bash
set -euo pipefail
shopt -u patsub_replacement 2>/dev/null || true
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
export KUBECONFIG=/etc/rancher/k3s/k3s.yaml
while IFS='=' read -r platform_key platform_value; do
  [ -n "$platform_key" ] || continue
  export "$platform_key=$platform_value"
done </etc/platform/platform.env
unset platform_key platform_value

log() {
  echo "$(date -u +%Y-%m-%dT%H:%M:%SZ) $(basename "$0"): $*"
}

secret() {
  local attempt
  for attempt in $(seq 1 30); do
    if aws secretsmanager get-secret-value --region "$REGION" --secret-id "$1" --query SecretString --output text 2>/dev/null; then
      return 0
    fi
    sleep 10
  done
  log "cannot read secret $1"
  return 1
}

param() {
  aws ssm get-parameter --region "$REGION" --name "$1" --query Parameter.Value --output text
}

imds() {
  local token
  token=$(curl -fsS -X PUT http://169.254.169.254/latest/api/token -H 'X-aws-ec2-metadata-token-ttl-seconds: 300')
  curl -fsS -H "X-aws-ec2-metadata-token: $token" "http://169.254.169.254/latest/meta-data/$1"
}

set_env() {
  if grep -q "^$1=" /etc/platform/platform.env; then
    sed -i "s|^$1=.*|$1=$2|" /etc/platform/platform.env
  else
    echo "$1=$2" >>/etc/platform/platform.env
  fi
  export "$1=$2"
}

render() {
  local content name
  content=$(<"$1")
  for name in $(compgen -v); do
    case "$name" in
      [A-Z]*) if [ -n "${!name+x}" ]; then content=${content//__${name}__/${!name}}; fi ;;
    esac
  done
  printf '%s\n' "$content"
}

render_dir() {
  local file
  for file in $(find "$1" -maxdepth 1 -name '*.yaml' | sort); do
    render "$file"
    printf -- '---\n'
  done
}

check_placeholders() {
  local left
  left=$(grep -oE '__[A-Z][A-Z0-9_]*__' "$1" | sort -u | tr '\n' ' ' || true)
  if [ -n "$left" ]; then
    log "unresolved placeholders in $1: $left"
    return 1
  fi
}

ensure_namespace() {
  kubectl create namespace "$1" --dry-run=client -o yaml | kubectl apply -f - >/dev/null
}

#!/bin/bash
. "$(dirname "$0")/lib.sh"
log="$ROOT/evidence/rebuild-$(date -u +%Y%m%dT%H%M%SZ).log"
mkdir -p "$ROOT/evidence"
: "${TF_VAR_alert_email:?export TF_VAR_alert_email first}"
start=$(date +%s)
terraform -chdir="$ROOT/infra/live" destroy -auto-approve | tee -a "$log"
middle=$(date +%s)
terraform -chdir="$ROOT/infra/live" apply -auto-approve | tee -a "$log"
applied=$(date +%s)
url="https://$(terraform -chdir="$ROOT/infra/live" output -raw alb_dns_name)"
until [ "$(curl -k -s -o /dev/null -m 3 -w '%{http_code}' "$url/readyz")" = "200" ]; do
  sleep 10
done
ready=$(date +%s)
{
  echo "destroy: $((middle - start)) s"
  echo "apply: $((applied - middle)) s"
  echo "apply to app ready: $((ready - middle)) s"
  echo "total: $((ready - start)) s"
} | tee -a "$log"

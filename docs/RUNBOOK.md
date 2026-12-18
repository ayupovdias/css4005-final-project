# Runbook: build, collect evidence, drill, tear down

All commands run from the repository root in bash, with the AWS keys exported as in the README (step 1). Save screenshots in `docs/evidence/` with the prefix `ci-dias-ayupov-0097` visible (console header, resource names or command output).

## 1. Build

| Step | Command | Check |
|---|---|---|
| Bootstrap | `terraform -chdir=infra/bootstrap apply` | outputs `state_bucket`, `ecr_repository_url`, `github_ci_role_arn` |
| GitHub variable | Settings → Secrets and variables → Actions → Variables → `AWS_ROLE_ARN` | CI on `main` pushes an image |
| Platform | `export TF_VAR_alert_email=...` then `terraform -chdir=infra/live init -backend-config="bucket=..."` and `apply` | `terraform output app_url` |
| Email | confirm the SNS subscription mail | topic shows 1 confirmed subscription |
| App ready | `curl -k "$(terraform -chdir=infra/live output -raw app_url)/readyz"` | `{"ready":true,...}` |

Boot logs of every VM go to the log group `/ci-dias-ayupov-0097/system` (stream `<instance-id>/cloud-init`). On a VM: `scripts/ssm-run.sh k3s-server "tail -n 80 /var/log/cloud-init-output.log"`.

## 2. Evidence for each report section

| Report section | Run | Screenshot / output to keep |
|---|---|---|
| 1 Variant | `scripts/collect-evidence.sh` (01, 02) | tfvars file, `/info` with `thesis-topics` and the owner |
| 3 Networking | `scripts/network-checks.sh` | subnets, route tables, SG rules, NACL, "BLOCKED" from the NAT, "OPEN" from the app tier |
| 4 Cluster | `scripts/kubectl.sh get nodes -L topology.kubernetes.io/zone` · `get pods -n thesis -o wide` · `get hpa -n thesis` | nodes in 1a and 1b, pods in both zones, HPA target 70 % |
| 4 Hardening | `collect-evidence.sh` (09, 10, 11) | `systemctl status`, `ss -tulpn`, no port 22 |
| 4 Rollout | push a small change to `main`, keep `scripts/watch-site.sh /api/items 300` running | green deploy job, `rollout history`, 0 failed requests |
| 4 Rollback | Actions → rollback → Run workflow | job log, `rollout history` |
| 4 Zone drill | `scripts/drill-zone.sh us-east-1a`, later `--restore` | pods moved to 1b, failed requests count |
| 5 LB | EC2 console → Load balancers, target group health | 2 zones, `/readyz` checks, HTTPS listener, certificate |
| 5 Load test | `scripts/load-test.sh` with `scripts/grafana-tunnel.sh` open | k6 summary, HPA 2 → more → 2, ASG size, Grafana and CloudWatch graphs |
| 5 Self-healing | `scripts/drill-self-healing.sh` | new pod, replaced VM, ASG activity |
| 6 Storage | `scripts/presign-demo.sh`, `collect-evidence.sh` (13–16) | bucket settings, lifecycle JSON, 200 then 403, snapshot list |
| 7 Database | `scripts/db-checks.sh` | denied actions, weak password rejected, replication, backups |
| 7 Restore | `scripts/drill-restore.sh` | restore duration and row counts |
| 7 Failover | `scripts/drill-db-failover.sh` then `scripts/drill-db-failback.sh` | measured recovery time, marker row still there |
| 8 Secrets | `collect-evidence.sh` (08, 17, 18), `scripts/rotate-app-rw-password.sh` | file modes in the pod, secret names, role policies, 0 failed requests |
| 9 CI/CD | GitHub Actions page | one green run, one run blocked by a check (for example a test that fails on purpose in a branch) |
| 10 Security | CI logs of gitleaks and Trivy | finding counts for the table |
| 11 IaC | `scripts/rebuild-timing.sh` | destroy and apply times, app ready time |
| 12 Monitoring | CloudWatch dashboard `ci-dias-ayupov-0097-platform`, Grafana dashboard `thesis-topics` | all widgets with data |
| 12 Alert | 5xx test below | alarm email ALARM and then OK |
| 12 Logs | Logs Insights → saved query `ci-dias-ayupov-0097/follow-request-id` | one request in Traefik and app logs |
| 13 Cost | Billing → Cost Explorer, Budgets, Pricing Calculator | estimate, actual spend, budget alert |
| 13 Teardown | `terraform destroy`, `scripts/teardown-check.sh --delete-snapshots` | empty lists |

## 3. Show an alarm firing and resolving (5xx above 10 per minute)

```bash
scripts/kubectl.sh -n thesis scale deployment/thesis-topics --replicas=0
for i in $(seq 1 300); do curl -k -s -o /dev/null "$(terraform -chdir=infra/live output -raw app_url)/api/items"; sleep 0.3; done
scripts/kubectl.sh -n thesis scale deployment/thesis-topics --replicas=2
```

With no pods every request gets HTTP 503 (from Traefik or the ALB). The alarm `ci-dias-ayupov-0097-alb-5xx` goes to ALARM after about one minute and back to OK after the pods return. Both emails arrive.

## 4. Follow one request ID

```bash
curl -k -s -D - -o /dev/null "$(terraform -chdir=infra/live output -raw app_url)/api/items" | grep -i x-request-id
```

Paste the value into the saved query `ci-dias-ayupov-0097/follow-request-id` (replace `PASTE_REQUEST_ID`). The same value is the `trace_id` in the ALB access log under `s3://<bucket>/alb/`.

## 5. Tear down

```bash
terraform -chdir=infra/live destroy
scripts/teardown-check.sh --delete-snapshots
terraform -chdir=infra/bootstrap destroy
```

Take a screenshot of the empty `teardown-check.sh` output and of the EC2 console with no instances.

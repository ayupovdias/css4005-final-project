# Thesis Topics on AWS

CSS4005 Cloud Infrastructure Construction · Final project
**Dias Aiupov · S23069825 · CSS4005-ENG-1**

A small web app where students share thesis topics. It runs on a cloud platform that I built on AWS in the us-east-1 region (N. Virginia). Everything is code: Terraform, Kubernetes files and a CI/CD pipeline.

![Architecture](docs/architecture.png)

## The platform in short

- **Network**: VPC `10.234.0.0/16`, three tiers (public, app, database) in two zones, one NAT instance. No SSH: I log in with AWS Systems Manager.
- **Kubernetes**: one k3s server and 2–4 k3s agents in an Auto Scaling group. Traefik runs behind an HTTPS load balancer.
- **App**: 2–6 pods, HPA at 70 % CPU, rolling updates, automatic rollback.
- **Database**: MySQL 8.0 primary and replica on my own VMs. A dump every hour, disk snapshots every 2 hours, both kept 30 days.
- **Security**: passwords in Secrets Manager (never in Git or Terraform state), one IAM role per VM type, OIDC for CI, gitleaks and Trivy scans.
- **Monitoring**: CloudWatch dashboard and 10 alarms by email, Prometheus and Grafana, logs with a request ID, budget alert at 40 USD.

## My variant

| Field | Value |
|---|---|
| Theme | Thesis topics |
| Resource prefix | `ci-dias-ayupov-0097` |
| Region | `us-east-1` (N. Virginia) |
| VPC CIDR | `10.234.0.0/16` |
| Traffic pattern | steady |
| RPO / RTO | 4 h / 30 min |
| Monthly budget | 40 USD |
| Database | MySQL on VMs |
| ClickHouse | not needed |
| Cluster | k3s on autoscaled VMs |
| HPA CPU target | 70 % |
| Password | at least 14 characters, symbol not required |
| Alarms | CPU above 80 %, 5xx above 10 per minute |
| Backup retention | 30 days |

All values are in one file: [`infra/live/terraform.tfvars`](infra/live/terraform.tfvars).

## What you need

- An AWS account and an IAM user with admin rights (access key and secret key)
- Bash: Linux, macOS or WSL
- Terraform 1.11 or newer
- AWS CLI v2 and the Session Manager plugin
- `git` and `jq`
- k6 or Docker, only for the load test

## Deploy in 5 steps

Run all commands from the root folder of this repository.

### Step 1. Give your AWS keys to the terminal

```bash
export AWS_ACCESS_KEY_ID=...
export AWS_SECRET_ACCESS_KEY=...
export AWS_DEFAULT_REGION=us-east-1
aws sts get-caller-identity
```

The last command must show your account ID.

Keep the keys safe:

- Never write the keys into a file in this repository. CI does not need them: it uses OIDC.
- The keys live only in this terminal. A new terminal needs the three `export` lines again.
- When you finish, close the terminal or run `unset AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY`.

### Step 2. Create the base (only once)

The base is the bucket for the Terraform state, the image registry (ECR) and the role for GitHub Actions.

```bash
terraform -chdir=infra/bootstrap init
terraform -chdir=infra/bootstrap apply
```

- The GitHub repository is set in [`infra/bootstrap/terraform.tfvars`](infra/bootstrap/terraform.tfvars): `ayupovdias/css4005-final-project`.
- The base keeps its state file on your laptop: `infra/bootstrap/terraform.tfstate` (Git ignores it). Keep this file. You need it to delete the base later.
- If `apply` says that the GitHub OIDC provider already exists, set `create_github_oidc_provider = false` in the same file and run `apply` again.

### Step 3. Connect GitHub

1. Put the code in a public GitHub repository. Mine is https://github.com/ayupovdias/css4005-final-project.
2. Add a variable for GitHub Actions: **Settings → Secrets and variables → Actions → Variables → New repository variable**. Name: `AWS_ROLE_ARN`. Value: the output of this command:

   ```bash
   terraform -chdir=infra/bootstrap output -raw github_ci_role_arn
   ```

3. Push the code to `main`.

The pipeline tests and scans the code, builds the image and pushes it to ECR. The deploy job says "nothing to deploy", because the platform does not exist yet. This is OK.

### Step 4. Create the platform

```bash
export TF_VAR_alert_email="your-email@example.com"
terraform -chdir=infra/live init -backend-config="bucket=$(terraform -chdir=infra/bootstrap output -raw state_bucket)"
terraform -chdir=infra/live apply
```

1. Open the email from AWS Notifications and confirm the subscription. Without it, alarms do not reach you.
2. Wait 10–15 minutes. The VMs set themselves up and deploy the newest image from ECR.
3. Check the app:

   ```bash
   curl -k "$(terraform -chdir=infra/live output -raw app_url)/readyz"
   ```

   Open the same address in a browser. The browser warns about the certificate because it is self-signed. This is expected.

4. Commit the new `.terraform.lock.hcl` files.

### Step 5. Change the app

Push to `main`. The pipeline deploys the new image with a rolling update. If the new version is not ready in 5 minutes, it rolls back by itself. To roll back by hand, run the **rollback** workflow in the **Actions** tab. Leave the input empty to go back to the previous image.

## Useful scripts

| Command | What it does |
|---|---|
| `scripts/kubectl.sh get pods -n thesis -o wide` | runs kubectl on the k3s server |
| `scripts/shell.sh k3s-server` | opens a shell on a VM (also `mysql-primary`, `mysql-replica`, `nat`) |
| `scripts/grafana-tunnel.sh` | opens Grafana at http://localhost:3000 |
| `scripts/load-test.sh` | steady load test, logs pods and nodes |
| `scripts/network-checks.sh` | shows that the database port is closed to the public tier |
| `scripts/db-checks.sh` | database users, password policy, replication, backups |
| `scripts/presign-demo.sh` | upload a file and download it with a link that expires |
| `scripts/drill-zone.sh us-east-1a` | zone failure drill |
| `scripts/drill-self-healing.sh` | deletes a pod and an agent VM, they come back |
| `scripts/drill-db-failover.sh` | stops the database primary and promotes the replica |
| `scripts/drill-db-failback.sh` | returns the database to the normal layout |
| `scripts/drill-restore.sh` | restores the newest backup into a new database |
| `scripts/rotate-app-rw-password.sh` | changes the app database password with no downtime |
| `scripts/collect-evidence.sh` | saves command outputs for the report into `evidence/` |

Which screenshots and outputs go into the report: [`docs/RUNBOOK.md`](docs/RUNBOOK.md).

## Delete everything

```bash
terraform -chdir=infra/live destroy
scripts/teardown-check.sh --delete-snapshots
```

After grading, delete the base too:

```bash
terraform -chdir=infra/bootstrap destroy
```

## Cost

The platform costs about 112 USD per month if it runs all the time, or about 0.15 USD per hour. This is more than the 40 USD budget, so create the platform when you work and delete it after. A budget alert sends an email.

## Files

```
app/                  the web app (FastAPI)
tests/                unit tests and the password policy test
infra/bootstrap/      the base: state bucket, ECR, GitHub role
infra/live/           the platform and terraform.tfvars with my variant
infra/modules/        12 Terraform modules
k8s/app/              Kubernetes files for the app
k8s/platform/         Traefik, Fluent Bit, Prometheus, Grafana
scripts/              checks, drills, load test, evidence, teardown
loadtest/steady.js    k6 test for steady traffic
docs/                 diagram, design decisions (ADR), runbook
.github/workflows/    CI/CD and rollback
```

## More documents

- [`REPORT.md`](REPORT.md): the report. To make the PDF, run `sudo apt install python3-markdown` and `python3 scripts/build_report.py`, open `REPORT.html` in a browser and print it to PDF.
- [`docs/RUNBOOK.md`](docs/RUNBOOK.md): evidence, drills and screenshots.
- [`docs/adr/`](docs/adr/): why I chose each design.

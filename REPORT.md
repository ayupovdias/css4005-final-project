# CSS4005 Final Project Report

## 0. Cover

| Item | Value |
|---|---|
| Student | Dias Aiupov, S23069825 |
| Course / stream | CSS4005-ENG-1 |
| Track | AWS, own account (paid plan) |
| Region / zones | `eu-central-1` (Frankfurt), zones `eu-central-1a`, `eu-central-1b` |
| Repository | https://github.com/ayupovdias/css4005-final-project (public) |
| Demo video (if torn down) | `____` |
| Submission date | 18.12.2026 |

**Evidence marker.** In this report, a line that starts with **Evidence** shows where a screenshot or command output goes. Screenshots are in `docs/evidence/`, and the outputs of the scripts are in `evidence/`. All of them show the prefix `ci-dias-ayupov-0097`.

## 1. Variant applied

| Field | My value | Where it is applied (file / screenshot) |
|---|---|---|
| theme | Thesis topics | `APP_NAME=thesis-topics` and `APP_OWNER` in `k8s/app/10-configmap.yaml`; items are thesis topics (title, abstract, attachment); `/info` screenshot |
| resource_prefix | `ci-dias-ayupov-0097` | `prefix` in `infra/live/terraform.tfvars`; every name starts with it; `Project` tag through provider `default_tags`; console screenshots |
| vpc_cidr | `10.234.0.0/16` | `infra/modules/network/main.tf`: public `10.234.0.0/24`, `10.234.1.0/24`; app `10.234.10.0/24`, `10.234.11.0/24`; db `10.234.20.0/24`, `10.234.21.0/24` |
| traffic_pattern | steady | modest target tracking: agents ASG at 60 % CPU (`infra/modules/cluster/main.tf`), HPA at 70 % with a 5 minute scale-down window (`k8s/app/50-hpa.yaml`); constant-rate k6 test `loadtest/steady.js` |
| rpo | 4 h | EBS snapshots every 2 h (DLM), `mysqldump` every 1 h, async replication with lag under 1 s; `check` block in `infra/live/main.tf` fails if the snapshot interval is not below the RPO |
| rto | 30 min | restore test and failover drill timings in section 7 |
| monthly_budget_usd | 40 | `aws_budgets_budget` with email at 50/80/100 % actual and 100 % forecast (`infra/modules/monitoring/main.tf`) |
| db_engine | mysql | MySQL 8.0 primary + replica on VMs (`infra/modules/database`) |
| clickhouse_required | no | no ClickHouse node; the app runs without `CLICKHOUSE_URL` |
| cluster | k3s-on-autoscaled-vms | k3s server VM + agents in an Auto Scaling group over 2 zones (`infra/modules/cluster`) |
| hpa_cpu_target | 70 | `averageUtilization` in `k8s/app/50-hpa.yaml`, value from tfvars |
| password_min_length | 14 | MySQL `validate_password.length=14` (`infra/modules/database/sql/policy.sql`), app `PASSWORD_MIN_LENGTH=14`, `tests/test_password_policy.py` |
| password_require_symbol | no | MySQL `special_char_count=0`, app `PASSWORD_REQUIRE_SYMBOL=false`, Terraform passwords without symbols |
| alert_cpu_pct | 80 | 4 CPU alarms (agents, server, MySQL primary, replica) |
| alert_5xx_per_min | 10 | alarm `ci-dias-ayupov-0097-alb-5xx` = target 5xx + ALB 5xx per 60 s |
| backup_retention_days | 30 | DLM retain rule 30 days; S3 lifecycle expires `backups/` after 30 days |

**Evidence:** `infra/live/terraform.tfvars`, `curl -k https://<alb>/info`, resource list in the console with the prefix.

## 2. Architecture

### 2.1 Diagram

![Architecture](docs/architecture.png)

Traffic: user → ALB (HTTPS, 2 zones) → port 80 on k3s agents → Traefik → `thesis-topics` pods → MySQL primary. The replica follows the primary. All VMs reach AWS APIs through the NAT instance and S3 through the gateway endpoint. CI pushes images to ECR and deploys through SSM Run Command.

### 2.2 Shared responsibility

AWS is responsible for the physical data centers, the hypervisor, the network between zones, and the managed services I use (ALB, S3, ECR, Secrets Manager, SSM, CloudWatch, DLM, ACM). They keep these services available, patched and encrypted at rest when I ask.

I am responsible for everything I run on EC2: the Ubuntu operating system and its patches, k3s and its upgrades, MySQL (install, users, password policy, replication, backups, restore, failover, upgrades), the container image and its CVEs, the network design (subnets, routes, security groups, NACL), IAM roles and policies, secrets, TLS settings, monitoring and cost.

Self-hosting the database moves a lot of work from AWS to me. With RDS, AWS would do backups, point-in-time recovery, minor upgrades, Multi-AZ failover and monitoring. Here I built each of these: DLM snapshots, `mysqldump` timers, GTID replication, promote and failback scripts, a replication lag metric and alarm, and I must patch MySQL myself.

### 2.3 Architecture Decision Records

Full ADRs are in `docs/adr/`. Short form:

**ADR-0001 One NAT instance for both zones.** Context: private tiers need egress, a NAT Gateway in Frankfurt costs about 38 USD per month, two cost more than the budget. Decision: one t3.nano NAT instance with iptables masquerade, and a free S3 gateway endpoint. Alternatives: two NAT Gateways, one NAT Gateway, VMs in public subnets, interface endpoints. Consequences: about 8 USD per month instead of 38–76; single point of failure for egress only (inbound traffic and running pods are not affected); I patch it myself.

**ADR-0002 k3s server + agent Auto Scaling group.** Context: variant `k3s-on-autoscaled-vms`, EKS control plane costs 0.10 USD per hour. Decision: one tainted k3s server with a fixed IP, agents in an ASG (2–4) that join at boot with a token from Secrets Manager and the exact server version from an SSM parameter; ALB → Traefik through ServiceLB on the agents. Alternatives: EKS, 3 HA servers, AWS Load Balancer Controller. Consequences: cheap and simple; the control plane is a single point of failure for scheduling, not for serving.

**ADR-0003 Self-hosted MySQL with GTID replication and scripted failover.** Context: MySQL on VMs, RPO 4 h, RTO 30 min. Decision: primary in 1a, replica in 1b, async GTID replication over TLS, snapshots every 2 h, dumps every hour, promote and switch scripts. Alternatives: semi-sync, Group Replication, Orchestrator. Consequences: data loss on failover is the replication lag only; failover needs a person to run one script.

**ADR-0004 Self-signed TLS certificate in ACM.** Context: no domain for ACM DNS validation. Decision: Terraform `tls` provider creates the certificate, imported into ACM, TLS 1.2/1.3 policy, HTTP redirects to HTTPS. Alternatives: buy a domain, HTTP only. Consequences: browser warning, traffic still encrypted; a real domain needs only a certificate change.

**ADR-0005 Secrets never in git or Terraform state.** Decision: ephemeral `random_password` + write-only `secret_string_wo`; VMs and the k3s server read Secrets Manager at boot with their roles; pods get files from a Kubernetes Secret. Consequences: 2.80 USD per month for 7 secrets; rotation is done by a script with MySQL dual passwords and no downtime.

**ADR-0006 Deploy through SSM Run Command with GitHub OIDC.** Decision: CI assumes a role through OIDC, pushes the image, uploads manifests to S3 and runs `platform-deploy` on the k3s server through SSM; rollout status gates the job and undoes a bad rollout. Consequences: no open Kubernetes API, no stored keys, a full deploy history in SSM.

**ADR-0007 CloudWatch for infrastructure, Prometheus and Grafana for the app.** Decision: CloudWatch dashboard, alarms and logs; in-cluster Prometheus, kube-state-metrics and Grafana for RED, pods and HPA. Consequences: two tools, but each one fits its job; Prometheus data is short-lived.

## 3. Networking

**Subnet plan**

| Tier | Zone | CIDR | Route table / default route |
|---|---|---|---|
| public | eu-central-1a | 10.234.0.0/24 | `rt-public`: 0.0.0.0/0 → internet gateway |
| public | eu-central-1b | 10.234.1.0/24 | `rt-public`: 0.0.0.0/0 → internet gateway |
| app | eu-central-1a | 10.234.10.0/24 | `rt-app`: 0.0.0.0/0 → NAT instance ENI; S3 → gateway endpoint |
| app | eu-central-1b | 10.234.11.0/24 | `rt-app` (same) |
| db | eu-central-1a | 10.234.20.0/24 | `rt-db`: 0.0.0.0/0 → NAT instance ENI; S3 → gateway endpoint |
| db | eu-central-1b | 10.234.21.0/24 | `rt-db` (same) |

No subnet gives public IPs by default. Only the NAT instance has a public IP. The default security group of the VPC has no rules.

**Security group rules**

| Group | Rule | Source / destination | Port | Why |
|---|---|---|---|---|
| alb | inbound | 0.0.0.0/0 | 80 | HTTP, redirected to HTTPS |
| alb | inbound | 0.0.0.0/0 | 443 | HTTPS for users |
| alb | outbound | sg k3s-nodes | 80 | ALB to Traefik on the nodes |
| k3s-nodes | inbound | sg alb | 80 | only the ALB reaches the ingress |
| k3s-nodes | inbound | sg k3s-nodes | all | node to node: API 6443, kubelet 10250, flannel VXLAN 8472 |
| k3s-nodes | outbound | sg k3s-nodes | all | node to node |
| k3s-nodes | outbound | sg mysql | 3306 | app pods to MySQL |
| k3s-nodes | outbound | 0.0.0.0/0 | 80, 443 | through the NAT: AWS APIs, ECR, registries, Ubuntu mirrors |
| mysql | inbound | sg k3s-nodes | 3306 | only the app tier reaches the database |
| mysql | inbound | sg mysql | 3306 | replication between primary and replica |
| mysql | outbound | sg mysql | 3306 | replication client |
| mysql | outbound | 0.0.0.0/0 | 80, 443 | through the NAT: Secrets Manager, S3, CloudWatch, Ubuntu mirrors |
| nat | inbound | 10.234.0.0/16 | 80, 443 | traffic to forward |
| nat | outbound | 0.0.0.0/0 | 80, 443 | internet |

Chaining is by security group reference (`referenced_security_group_id`), not by CIDR. There is no 0.0.0.0/0 inbound rule except the ALB on 80/443. No rule allows port 22.

**Second layer.** A network ACL on both db subnets (`infra/modules/network/main.tf`). Inbound: TCP 3306 only from the two app subnets and the two db subnets, plus TCP 1024–65535 for return traffic. Outbound: TCP 1024–65535 to the app subnets, 3306 and 1024–65535 to the db subnets, 443 and 80 to the internet. Everything else is denied. So even a wrong security group could not open MySQL to the public subnets.

**Evidence:** `scripts/network-checks.sh`: from the NAT instance (public tier) `10.234.20.10:3306` gives **BLOCKED: connection timed out**; from the k3s server (app tier) it gives **OPEN**; the MySQL VMs have no public IP, so the internet cannot reach them. Screenshots of subnets, route tables, SG rules and NACL entries.

## 4. Compute, Linux and the Kubernetes cluster

**Templates and startup scripts.** Every VM is built from Ubuntu 24.04 by Terraform with gzip-compressed user data. The user data only writes a settings file (`/etc/platform/platform.env`) and the scripts from the repository, then runs one bootstrap script:

- NAT: `infra/modules/network/templates/nat.sh.tftpl`
- k3s server and agents: launch template `ci-dias-ayupov-0097-k3s-agent` and the server instance use `infra/modules/cluster/templates/userdata.sh.tftpl` + `files/k3s-bootstrap.sh`
- MySQL: `infra/modules/database/templates/userdata.sh.tftpl` + `files/mysql-bootstrap.sh`

A VM comes up fully configured with no manual step: it waits for the NAT, installs AWS CLI and the CloudWatch agent, reads its secrets with its role, installs k3s or MySQL, and starts its timers. There are no keys or passwords in user data, only secret ARNs.

**Hardening.**

- Services run as non-root users: `mysqld` as `mysql`, backups as `dbbackup`, metrics as `dbmonitor` (MySQL `auth_socket` users, no password files), the CloudWatch agent as `cwagent`, app containers as UID 10001, Prometheus and kube-state-metrics as 65534, Grafana as 472. k3s itself needs root.
- Patching: `unattended-upgrades` daily security updates on every VM; `mysql-*` packages are excluded so the database is upgraded in a planned window (replica first, then switchover).
- Closed ports: SSH is disabled (`ssh.socket` and `ssh.service`), MySQL X Protocol is off (`mysqlx=0`), no key pair is attached. IMDSv2 is required. All disks are encrypted.
- Remote access: SSM Session Manager only (`scripts/shell.sh <role>`), logged by AWS.

**Evidence:** `systemctl status k3s` on the server, `systemctl status mysql` and `ps -o user,comm -C mysqld` on the primary, `ss -tulpn` on both (no port 22, MySQL only on 3306).

**Cluster.** k3s server `10.234.10.10` in eu-central-1a, tainted `CriticalAddonsOnly=true:NoExecute`, with `--secrets-encryption`. Agents come from the launch template through the ASG `ci-dias-ayupov-0097-k3s-agents` (min 2, max 4) in both app subnets. Every node gets `topology.kubernetes.io/zone` and `platform/role` labels at registration.

**Evidence:** `scripts/kubectl.sh get nodes -L topology.kubernetes.io/zone` shows the server in 1a and agents in 1a and 1b.

**Workload** (`k8s/app/`):

- Deployment `thesis-topics`: 2 replicas, requests 100m CPU / 160Mi, limits 500m / 384Mi, startup and liveness probe on `/healthz`, readiness probe on `/readyz`, `runAsNonRoot`, read-only root file system, all capabilities dropped, seccomp `RuntimeDefault`. The namespace enforces the Pod Security Standard `restricted`.
- Zone spreading: `topologySpreadConstraints` on `topology.kubernetes.io/zone` and on the host name.
- Service `ClusterIP` port 80 → Ingress (class traefik) → Traefik (2 replicas spread over zones) ← ALB target group on port 80.
- ConfigMap `app-config`: app settings and variant values (rendered from tfvars at deploy).
- Secret `app-secrets`: created by `platform-sync-secrets` from Secrets Manager at boot, every 15 min and before each deploy; mounted as files at `/run/secrets/app` (mode 0440, group 10001); never in git.
- Image pull: secret `ecr-pull` built from `aws ecr get-login-password` with the server role and refreshed every 6 hours.

**HPA.** `autoscaling/v2`, CPU `averageUtilization: 70`, min 2, max 6, scale up at most 2 pods per minute, scale down 1 pod per minute after a 5 minute window.

**Evidence:** `kubectl get pods -n thesis -o wide` (pods in both zones), `kubectl get hpa -n thesis`.

**Rolling update and rollback.** Strategy `maxSurge: 1`, `maxUnavailable: 0`, `minReadySeconds: 5`, a 10 s `preStop` sleep and graceful shutdown in uvicorn. CI deploys a new image tag (git SHA). `rollout status` must pass within 300 s or the script runs `kubectl rollout undo`. Manual rollback: the `rollback` workflow redeploys the previous tag.

**Evidence:** `kubectl rollout history deployment/thesis-topics -n thesis`; `scripts/watch-site.sh` during a rollout: `____` failed requests of `____`; rollback workflow log.

**Node / zone failure drill.** `scripts/drill-zone.sh eu-central-1a`: cordon and drain all nodes in 1a, remove the 1a subnet from the ASG. Pods move to 1b, the ASG starts a replacement agent in 1b.

**Evidence:** nodes and pods before and after; user impact: `____` failed requests of `____` (log in `evidence/`).

## 5. Load balancing and auto scaling

**Listeners and health checks.** ALB `ci-dias-ayupov-0097-alb` in both public subnets. Listener 443 HTTPS (`ELBSecurityPolicy-TLS13-1-2-2021-06`, self-signed certificate in ACM) forwards to target group `ci-dias-ayupov-0097-tg-web` (HTTP 80, instances = k3s agents from the ASG). Listener 80 redirects to HTTPS (301). Health check `GET /readyz` every 15 s, healthy after 2, unhealthy after 3; it goes through Traefik to a pod, so it checks the DB and storage too. Invalid header fields are dropped. Access logs go to `s3://<bucket>/alb/`.

**Scaling that fits a steady pattern.**

- Pods: HPA at 70 % CPU. Steady traffic does not need fast reaction, so scale-down waits 5 minutes to avoid flapping.
- Nodes: target tracking on `ASGAverageCPUUtilization` = 60 %, warm-up 300 s. The target is below the 80 % alarm, so the group grows before the alarm fires.

**Load test.** `scripts/load-test.sh` runs k6 `loadtest/steady.js`: ramp to 60 requests per second in 2 minutes, hold 10 minutes, ramp down (80 % list, 15 % read one item, 5 % create). Thresholds: errors < 1 %, p95 < 1 s.

**Evidence:** k6 summary (requests, p95, errors: `____`), `evidence/load-test-*-scaling.log` with HPA replicas `____` → `____` → 2 and ASG size `____`, Grafana panels (rate, p95, pods, HPA), CloudWatch ALB request and latency widgets.

**Self-healing demo.** `scripts/drill-self-healing.sh`: one pod is deleted and comes back in seconds; one agent VM is terminated, the ALB stops sending traffic to it, the ASG starts a new VM, it joins the cluster by itself. Failed requests: `____`.

**HTTPS.** Self-signed certificate (ADR-0004). The browser shows "Not secure / certificate not trusted" because no public CA signed it. With a real domain I would use an ACM certificate with DNS validation and a Route 53 alias record.

## 6. Storage

**Bucket** `ci-dias-ayupov-0097-data-<account-id>`: versioning on, default encryption SSE-S3 (AES-256), all four Block Public Access settings on, object ownership "bucket owner enforced", bucket policy denies any request without TLS and allows only the ALB log service to write `alb/`.

**Lifecycle** (`infra/modules/storage/main.tf`):

| Rule | Prefix | Action |
|---|---|---|
| attachments-to-infrequent-access | `attachments/` | current versions → STANDARD_IA after 30 days; old versions expire after 30 days |
| logical-backups-retention | `backups/` | expire after 30 days (variant); old versions after 1 day |
| alb-access-logs | `alb/` | expire after 14 days |
| release-manifests | `k8s/releases/` | expire after 30 days |
| abort-incomplete-uploads | all | abort after 7 days |

**Presigned URLs.** The app stores attachments under `attachments/items/<id>/<uuid>`. `GET /api/items/{id}/attachment/url` returns a presigned GET URL that lives 300 s, and `GET /api/items/{id}/attachment` redirects to it. The node role can only read and write `attachments/*`.

**Evidence:** `scripts/presign-demo.sh`: upload, download HTTP 200, after 305 s HTTP 403 (Request has expired), unsigned GET HTTP 403; `get-bucket-lifecycle-configuration` JSON; versioning, encryption and public access block output.

**DB data disk.** Each MySQL VM has a separate encrypted gp3 volume (10 GiB) mounted at `/var/lib/mysql`; the OS disk is separate (16 GiB). DLM policy targets the tag `Snapshot=ci-dias-ayupov-0097-mysql-data`: a snapshot every 2 hours, each kept 30 days.

**Evidence:** `lsblk` and `df -h` on the primary; snapshot list with dates; DLM policy.

## 7. Self-hosted database

**Engine and placement.** MySQL 8.0 from the Ubuntu 24.04 archive. Primary `10.234.20.10` in eu-central-1a (server_id 1), replica `10.234.21.10` in eu-central-1b (server_id 2), both t3.micro with 256 MB buffer pool and a 1 GB swap file. Replication: asynchronous, GTID auto-position, over TLS (`REQUIRE SSL`, `SOURCE_SSL=1`); the replica is `super_read_only`. The replica publishes `ReplicationLagSeconds` every minute; an alarm fires above 60 s or when data stops.

**Evidence:** `SHOW REPLICA STATUS\G` (IO and SQL running, `Seconds_Behind_Source: 0`), lag widget.

**ClickHouse.** Not required by my variant.

**Roles** (`infra/modules/database/sql/roles.sql`):

| User | Host | Rights | Used by |
|---|---|---|---|
| admin | localhost, app tier | ALL on `thesis.*` | schema owner, creates the `items` table; not used by the app |
| app_rw | app tier `10.234.10.0/255.255.254.0` | SELECT, INSERT, UPDATE, DELETE on `thesis.*` | the app (DML only) |
| app_ro | app tier | SELECT on `thesis.*` | Grafana report panel on the replica |
| repl | db tier, TLS required | REPLICATION SLAVE, CLIENT | replica |
| backup | localhost, auth_socket as OS user `dbbackup` | SELECT, SHOW VIEW, TRIGGER, LOCK TABLES | `mysqldump` timer |
| monitor | localhost, auth_socket as `dbmonitor` | REPLICATION CLIENT | lag metric timer |

**Evidence:** `scripts/db-checks.sh` (a pod in the app tier tries each action): app_rw `CREATE TABLE` → ERROR 1142 denied; app_rw `DROP TABLE` → denied; app_ro `INSERT` → denied; app_ro `DELETE` → denied; SELECT works for both.

**Password policy.** `component_validate_password` with `policy=MEDIUM`, `length=14`, `mixed_case_count=1`, `number_count=1`, `special_char_count=0`, `check_user_name=ON`. `CREATE USER ... IDENTIFIED BY 'thesis2026'` is rejected (ERROR 1819). The app checker `/api/admin/check-password` uses the same rules (`PASSWORD_MIN_LENGTH=14`, `PASSWORD_REQUIRE_SYMBOL=false`).

**Evidence:** `mysql-policy-check` output; app checker JSON for `thesis2026` (ok: false) and `ThesisTopics2026Strong` (ok: true).

**Backups and RPO.**

- EBS snapshots of both data disks every 2 hours (DLM), kept 30 days.
- `mysqldump --single-transaction` every hour by a systemd timer on the writable node, gzip, uploaded to `s3://<bucket>/backups/mysql/`, kept 30 days.
- Replication to another zone, lag normally under 1 s.

Worst case data loss: replication lag for a node failure, 1 hour for a logical mistake, 2 hours for a lost disk. All are below the 4 h RPO.

**Restore test.** `scripts/drill-restore.sh` runs a backup, then `mysql-restore-test` downloads the newest dump, restores it into a new database `thesis_restore_<time>`, compares row counts with the live database and prints the duration.

**Evidence:** restore output: live rows `____`, restored rows `____`, duration `____` s (target 1800 s).

**Failover drill.** `scripts/drill-db-failover.sh`: write a marker row, stop the primary VM, promote the replica (`STOP REPLICA; RESET REPLICA ALL; read_only OFF`), run `platform-switch-db 10.234.21.10` (SSM parameter + ConfigMap + rolling restart), wait for `/readyz` = 200, read the marker row.

**Evidence:** measured recovery time `____` s (target 1800 s); downtime seen by users `____` s (`watch-site` log); marker row present, data loss 0 rows. `scripts/drill-db-failback.sh` returns to the original layout.

**Self-hosted vs managed (RDS for MySQL)**

| | Self-hosted (this project) | Amazon RDS for MySQL |
|---|---|---|
| Backups | I built DLM snapshots + hourly dumps + restore script | automated backups and point-in-time restore to the second |
| Patching | I patch Ubuntu and MySQL, in a window I choose | AWS patches in a maintenance window |
| Failover | my scripts, a person runs them, a few minutes | Multi-AZ automatic failover in 1–2 minutes |
| Monitoring | my CloudWatch agent config + custom lag metric | Enhanced Monitoring, Performance Insights |
| Cost (2 × t3.micro class) | about 17.5 USD VMs + 4 USD disks per month | about 30–35 USD for db.t3.micro Multi-AZ + storage |
| Effort | high: many scripts to write, test and maintain | low |
| Control | full: any setting, any plugin, OS access | limited: parameter groups, no OS access |

Conclusion: I would choose RDS for a real product with a small team, because backups, PITR and failover are tested by AWS. I would self-host only when I need full control (special plugins or versions), have strong DBA skills, or when cost at large scale matters more than people's time. For learning, self-hosting showed me what RDS does for me.

## 8. Identity and secrets

**Roles** (`infra/modules/iam`; each VM type has its own role and instance profile, all with `AmazonSSMManagedInstanceCore`):

| Role | Can do | Why |
|---|---|---|
| `ci-dias-ayupov-0097-k3s-server` | read 5 secrets (k3s token, SECRET_KEY, app_rw, app_ro, Grafana); pull the app image and get ECR tokens; read `k8s/*` and read/write `attachments/*` in the bucket; get/put `/ci-dias-ayupov-0097/app/*` and `/k3s/*` parameters; write logs to `/ci-dias-ayupov-0097/*`; put metrics only in `CWAgent` and `ci-dias-ayupov-0097/MySQL` | creates Kubernetes secrets, pull secret, deploys |
| `ci-dias-ayupov-0097-k3s-agent` | read only the k3s token; read/write `attachments/*`; read `/k3s/*` parameters; logs and metrics | joins the cluster; app pods use S3 through it |
| `ci-dias-ayupov-0097-mysql` | read the 4 DB secrets; read/write `backups/*`; logs and metrics | bootstrap, backups, lag metric |
| `ci-dias-ayupov-0097-nat` | SSM only | management |
| `ci-dias-ayupov-0097-dlm` | AWS managed DLM service role | snapshots |
| `ci-dias-ayupov-0097-github-ci` | push/pull one ECR repository; put `k8s/releases/*`; describe instances; `ssm:SendCommand` only with `AWS-RunShellScript` and only to instances tagged `Project=ci-dias-ayupov-0097` and `Role=k3s-server`; read command results | CI/CD through OIDC, only from the `main` branch |

No VM and no workflow has access keys.

**Secrets in Secrets Manager:** `ci-dias-ayupov-0097/db/admin`, `db/app_rw`, `db/app_ro`, `db/repl`, `app/secret_key` (48 characters), `k3s/token`, `grafana/admin`. Terraform generates them as ephemeral values and writes them with `secret_string_wo`, so they are not in the plan, the state or any output.

**Delivery.** VMs read secrets at boot with their role: the k3s token goes to `/etc/rancher/k3s/token` (0600, root); MySQL passwords are passed on stdin only. Pods read `/run/secrets/app/db_password` and `/run/secrets/app/secret_key` through `DB_PASSWORD_FILE` and `SECRET_KEY_FILE`; files are owned by root, group 10001, mode 0440.

**Evidence:** `kubectl exec ... -- ls -lnL /run/secrets/app`; secret list (names only); role policies (`collect-evidence.sh` 17, 18).

**Nothing secret in git, images, user data or outputs.** gitleaks scans the full history in CI; the Dockerfile copies only `app/`; user data contains ARNs only; Terraform outputs contain names, never values; state is in a private, versioned, encrypted S3 bucket with a TLS-only policy and S3 native locking.

**Rotation plan (and done).** `scripts/rotate-app-rw-password.sh`: (1) put a new password as `AWSPENDING`; (2) on the primary `ALTER USER app_rw ... RETAIN CURRENT PASSWORD` (both passwords work); (3) move `AWSCURRENT` to the new version; (4) sync the Kubernetes Secret and `rollout restart`; (5) `DISCARD OLD PASSWORD`. Old pods keep working with the old password until they are replaced, so there is no downtime.

**Evidence:** script output, failed requests during rotation: `____`.

## 9. Containers and CI/CD

**Image.** Multi-stage Dockerfile from the template: dependencies in a virtualenv in a build stage, `python:3.12-slim` runtime with `apt-get upgrade`, user `app` (UID 10001), `HEALTHCHECK`. Pushed to ECR `ci-dias-ayupov-0097/thesis-topics` with the full git SHA as tag. The repository has `IMMUTABLE` tags, scan on push and a lifecycle rule that keeps 30 images.

**Pipeline** (`.github/workflows/ci.yml`):

1. lint (ruff, shellcheck) and unit tests, password policy test
2. gitleaks on the full git history
3. `terraform fmt -check`, `terraform validate` for both roots, Trivy IaC scan
4. build image, Trivy image scan (fails on CRITICAL), report of HIGH
5. on `main` only: OIDC login, push the SHA tag, ECR scan summary
6. deploy: upload manifests, SSM Run Command `platform-deploy <sha>`, `rollout status` gate, automatic `rollout undo` on failure

**Evidence:** screenshot of a green run, and a run blocked by a check: `____` (which check).

**Deploy and rollback.** **Evidence:** deploy job log with `deployment "thesis-topics" successfully rolled out`; rollback workflow run and `rollout history`.

**How CI authenticates.** GitHub OIDC → `sts:AssumeRoleWithWebIdentity` on `ci-dias-ayupov-0097-github-ci`. The trust policy allows audience `sts.amazonaws.com` and subject `repo:ayupovdias/css4005-final-project:ref:refs/heads/main` only. Credentials live one hour. I chose this because nothing long-lived is stored in GitHub and the role is limited to this one repository and branch.

## 10. Security checks — findings table

| Check | Tool | Finding | Severity | Status (fixed / accepted + why) |
|---|---|---|---|---|
| Secret scan | gitleaks (full history) | `____` leaks in `____` commits; `.env.example` and test fixtures are allow-listed in `.gitleaks.toml` | — | pass |
| Image scan | Trivy / ECR | CRITICAL: `____` (build fails if > 0, unfixed ignored); HIGH: `____` | `____` | fixed by `apt-get upgrade` and pinned versions; remaining HIGH accepted until upstream fix |
| IaC scan | Trivy config | AWS-0104 egress 0.0.0.0/0 on 80/443 (nodes, db, NAT) | CRITICAL | accepted: needed for NAT egress, ports limited, recorded in `.trivyignore.yaml` |
| IaC scan | Trivy config | AWS-0053 ALB is internet-facing | HIGH | accepted: it is the public entry point |
| IaC scan | Trivy config | AWS-0057 IAM `*` resource for `ecr:GetAuthorizationToken`, `ec2:Describe*`, `ssm:GetCommandInvocation`, `cloudwatch:PutMetricData` | HIGH | accepted: these actions have no resource-level permissions; PutMetricData is limited by namespace |
| IaC scan | Trivy config | AWS-0095 / AWS-0136 SNS topic without a customer managed key | HIGH | accepted: alarm mails carry no secrets; a CMK costs 1 USD per month and needs a key policy for CloudWatch |
| IaC scan | Trivy config | AWS-0132 S3 without a customer managed key | HIGH | accepted: SSE-S3 is required for ALB access logs and is free |
| IaC scan | Trivy config | AWS-0178 no VPC flow logs | MEDIUM | accepted for cost; in production I would send reject logs to S3 |
| IaC scan | Trivy config | AWS-0017, 0027, 0033, 0098, 0089 (CMK, bucket logging) | LOW | accepted: AWS managed keys are enough here |
| Password policy | MySQL + app + CI test | weak password rejected in MySQL (ERROR 1819), app returns ok: false, CI test passes 60 cases | — | pass |
| Network review | manual (section 3) | no 0.0.0.0/0 inbound except ALB 80/443; DB only from app tier; NACL second layer | — | pass |
| Storage review | manual (section 6) | Block Public Access on, encryption on bucket and every disk, TLS-only bucket policy | — | pass |
| IAM review | manual (section 8) | pods on a node can use the node role through IMDS (hop limit 2) | MEDIUM | accepted: the role only allows `attachments/*`; in production I would use per-pod identity |
| TLS | manual | HTTPS with TLS 1.2/1.3, HTTP redirects; certificate is self-signed | LOW | accepted: no domain (ADR-0004) |

**Evidence:** CI logs of gitleaks and both Trivy scans.

## 11. Infrastructure as Code

```
infra/
  bootstrap/            state bucket, ECR, GitHub OIDC role (local state, kept safe, not in git)
  live/                 main.tf (module calls only), variables.tf, terraform.tfvars (variant), outputs.tf
  modules/
    network/            VPC, 6 subnets, IGW, NAT instance or gateway, routes, S3 endpoint, db NACL
    security/           security groups and rules
    iam/                instance roles and profiles, DLM role
    secrets/            Secrets Manager with ephemeral, write-only passwords
    storage/            bucket, policy, lifecycle, manifests, DLM policy
    database/           MySQL VMs, EBS data disks, bootstrap scripts, SQL
    cluster/            k3s server, launch template, ASG, scaling policy, SSM parameters
    loadbalancer/       ALB, target group, listeners, certificate
    monitoring/         log groups, SNS, alarms, dashboard, saved queries, budget
    tfstate/ registry/ github-oidc/   used by bootstrap
k8s/app, k8s/platform   manifests applied by CI (through SSM) and by the server at boot
```

**State.** Remote S3 backend (`use_lockfile = true`, S3 native locking), bucket versioned, encrypted, private, TLS-only. No secret values in state because of ephemeral resources and write-only arguments (only the self-signed certificate key is there).

**fmt / validate in CI.** `terraform fmt -check -recursive infra` and `terraform validate` for `bootstrap` and `live`.

**Reproducibility.** `scripts/rebuild-timing.sh`: `terraform destroy` → `terraform apply` → app ready. The server deploys the last good image by itself, so no manual step is needed.

**Evidence:** destroy `____` s, apply `____` s, app ready `____` s after apply, total `____` min.

## 12. Monitoring and logging

**Dashboards.**

- CloudWatch `ci-dias-ayupov-0097-platform`: ALB requests, 5xx, p50/p95 latency, healthy/unhealthy targets; node CPU and memory; ASG size; MySQL replication lag, connections, data disk usage, CPU; latest app requests from the logs.
- Grafana `thesis-topics` (dashboard as code in `k8s/platform/41-grafana-dashboard.yaml`): RED from `/metrics` (requests per second by route, 5xx rate and error ratio, p50/p95 latency), pod CPU and memory, pod restarts, HPA current/desired/max replicas, pods per node, and a count of topics read from the replica as `app_ro`.

**Evidence:** both dashboards with data during the load test.

**Alerts** (all send ALARM and OK to SNS email):

| Alarm | Threshold |
|---|---|
| `cpu-agents`, `cpu-server`, `cpu-mysql-primary`, `cpu-mysql-replica` | CPU > 80 % (variant) for 5 min |
| `alb-5xx` | target 5xx + ALB 5xx > 10 per minute (variant) |
| `alb-unhealthy-targets` | any unhealthy target for 2 min |
| `alb-p95-latency` | p95 > 1 s for 3 min |
| `mysql-replication-lag` | lag > 60 s for 3 min, or no data |
| `mysql-primary-disk`, `mysql-replica-disk` | data disk > 80 % |

Plus the budget alert at 40 USD.

**Firing and resolving.** Scale the Deployment to 0 and send requests: every request gets HTTP 503, `alb-5xx` goes to ALARM, then back to OK after the pods return (runbook section 3).

**Evidence:** both emails (ALARM and OK) and the alarm history.

**Central logs.** Fluent Bit DaemonSet ships app pod JSON logs to `/ci-dias-ayupov-0097/app` and Traefik JSON access logs to `/ci-dias-ayupov-0097/ingress`. The CloudWatch agent ships MySQL error and slow logs to `/ci-dias-ayupov-0097/mysql` and boot logs to `/ci-dias-ayupov-0097/system`. Retention 14 days. ALB access logs go to S3.

**Request ID.** The app takes `X-Request-ID` or, if it is missing, the Root of the ALB `X-Amzn-Trace-Id`, writes it on every log line and returns it in the `x-request-id` header. Traefik keeps the `X-Amzn-Trace-Id` header in its access log. The saved Logs Insights query `ci-dias-ayupov-0097/follow-request-id` searches both log groups for one ID, and the same ID is the `trace_id` in the ALB access log.

**Evidence:** query result with the Traefik line and the app line of one request.

## 13. High availability, Well-Architected and cost

**Zone-failure drill.** Results are in section 4: pods rescheduled to eu-central-1b, user impact `____` failed requests of `____`.

**Well-Architected review**

*Operational excellence.* Everything is code: Terraform modules, manifests, scripts and the pipeline. VMs configure themselves at boot, and every change goes through CI with tests and scans. Runbook and drill scripts make operations repeatable, and SSM keeps a history of commands. Evidence: rebuild timing, CI runs, runbook.

*Security.* Three tiers with security groups chained by reference and a NACL on the database tier. No SSH and no public IPs on app or database VMs. One IAM role per VM type and an OIDC role for CI, with no access keys. Secrets live in Secrets Manager and never in state. Encryption is on for disks, bucket, replication and HTTPS. gitleaks and Trivy run in CI. Evidence: sections 3, 8, 10.

*Reliability.* The app runs in two zones: ALB, agents, Traefik and pods are spread, and the PDB keeps one pod during drains. Self-healing comes from Kubernetes and the ASG. The database has a replica in the other zone, backups every hour and snapshots every 2 hours, and tested restore and failover. Known single points: the k3s server (scheduling only) and the NAT instance (egress only). Evidence: drills in sections 4, 5 and 7.

*Performance efficiency.* Two levels of scaling: HPA for pods and target tracking for nodes. Burstable t3 instances fit steady, low traffic. The load test measured p95 `____` ms at 60 requests per second. Evidence: k6 summary and graphs.

*Cost optimization.* NAT instance instead of NAT Gateways, a free S3 gateway endpoint, small instances, lifecycle rules, short log retention, and destroying the platform when idle. A budget alert is set at 40 USD. Evidence: cost section.

*Sustainability.* The platform runs only while it is needed and is destroyed after work. Instances are small and scale in. Old data, logs and images expire. The next step would be Graviton (ARM) instances, which use less energy per request.

**Cost.** Estimate for 24/7 in eu-central-1 (on-demand list prices):

| Item | Monthly USD |
|---|---|
| EC2: 3 × t3.small (server + 2 agents) | 52.56 |
| EC2: 2 × t3.micro (MySQL) | 17.52 |
| EC2: 1 × t3.nano (NAT) | 4.38 |
| ALB (hours + about 0.1 LCU) | 20.29 |
| Public IPv4 (2 ALB + 1 NAT) | 10.95 |
| EBS gp3 120 GB + snapshots | 11.53 |
| Secrets Manager (7 secrets) | 2.80 |
| CloudWatch (17 custom metrics, 10 alarms, logs) | 6.73 |
| S3, ECR, data transfer | 0.20 |
| **Total** | **about 127** |

This is more than the 40 USD budget, so I do not run it 24/7. At about 0.17 USD per hour, `____` hours of work during the project cost about `____` USD. Actual spend from Cost Explorer for the project period: `____` USD (screenshot). Pricing Calculator estimate: `____` (link and screenshot).

Optimizations applied:

1. NAT instance instead of two NAT Gateways (saves about 70 USD per month).
2. Destroy when idle and rebuild from code (pay for hours used, not 730 hours).
3. S3 gateway endpoint so backups and attachments do not pass through the NAT.
4. Small burstable instances and a tainted server, so 2 agents carry the app.
5. Lifecycle to STANDARD_IA, 30-day expiry for backups, 14-day logs.

Would apply next: Graviton t4g instances (about 20 % cheaper), Spot instances for agents (about 60–70 % cheaper), scheduled scale-in at night, a Savings Plan for a long-running setup.

**Evidence:** Budgets page with the 40 USD budget, Cost Explorer for the period.

**Teardown proof.** After grading: `terraform destroy` for `live`, `scripts/teardown-check.sh --delete-snapshots`, `terraform destroy` for `bootstrap`.

**Evidence:** empty `teardown-check.sh` output and the EC2 console with no instances.

## 14. Reflection

**The hardest problem.** Making new k3s nodes join the cluster by themselves, safely and in the right order. An agent must not start before the NAT works, it must not use a hard-coded token, and it must never run a newer k3s version than the server. I solved it with three things: every bootstrap first waits until the internet is reachable through the NAT; the join token is read from Secrets Manager with the agent role and written to a 0600 file; and the server writes its exact version to an SSM parameter, which agents wait for and install. A server timer removes nodes that stay NotReady after a VM is terminated. Now a terminated agent is replaced with no manual step.

**What I would do differently or next.**

- Three k3s servers with embedded etcd for a highly available control plane.
- A real domain with an ACM certificate.
- Per-pod AWS identity instead of the node role.
- Automatic DB failover with health checks, or RDS for a real product.
- Graviton and Spot instances to cut cost.
- VPC flow logs and an alert on rejected traffic.

**Sources and tools used.**

- Course template `weeebdev-edu/css4005-final-project`, assignment, rubric and free tier guide.
- AWS documentation (VPC, EC2, ALB, S3, IAM, Secrets Manager, SSM, CloudWatch, DLM, Budgets).
- Terraform registry documentation for the AWS, random and tls providers.
- k3s documentation and the Traefik Helm chart values.
- MySQL 8.0 Reference Manual (replication with GTIDs, validate_password, dual passwords).
- Fluent Bit, Prometheus, kube-state-metrics, Grafana and k6 documentation.
- Tools: Terraform, AWS CLI, kubectl, GitHub Actions, Trivy, gitleaks, k6.

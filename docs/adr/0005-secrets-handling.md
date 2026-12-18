# ADR-0005: Secrets stay in Secrets Manager, never in git or Terraform state

Status: accepted

## Context

The platform needs DB passwords (admin, app_rw, app_ro, repl), the app SECRET_KEY, the k3s join token and the Grafana admin password. Nothing secret may be in git, user data, images or Terraform outputs.

## Decision

- Terraform generates every password with an ephemeral `random_password` and writes it with the write-only argument `secret_string_wo` of `aws_secretsmanager_secret_version`. The values are never saved in the plan or in the state.
- Passwords follow my variant policy: at least 14 characters (I use 24), upper case, lower case and digits, no symbol required.
- VMs read secrets at boot with their instance role. The k3s join token is written to a 0600 file. MySQL passwords are only passed on stdin to the `mysql` client.
- The k3s server creates the Kubernetes Secret `app-secrets` from Secrets Manager at boot, every 15 minutes and on every deploy. Pods mount it as files (`DB_PASSWORD_FILE`, `SECRET_KEY_FILE`), owner root, group = app group, mode 0440. k3s encrypts Secrets at rest (`--secrets-encryption`).
- Rotation of `app_rw` has no downtime: MySQL dual passwords (`RETAIN CURRENT PASSWORD`), then a rolling restart, then `DISCARD OLD PASSWORD`.

## Alternatives considered

- SSM Parameter Store SecureString: free, but Secrets Manager has versions and staging labels that make rotation easy.
- `random_password` resources: simpler, but the values end up in the state file.

## Consequences

- Secrets Manager costs 0.40 USD per secret per month (7 secrets, 2.80 USD).
- Secrets use `recovery_window_in_days = 0`, so `terraform destroy` and `apply` can recreate them right away.
- Terraform keeps only the first value (version 1). Later rotations are done by the rotation script, and Terraform does not revert them.

# ADR-0006: Deploy from GitHub Actions through SSM Run Command with OIDC

Status: accepted

## Context

CI must push the image and update the Deployment. The Kubernetes API of the k3s server is in a private subnet. Long-lived AWS keys in GitHub Secrets are a risk.

## Decision

- GitHub Actions gets short-lived AWS credentials through OIDC (`aws-actions/configure-aws-credentials`). The IAM role trusts only `repo:ayupovdias/css4005-final-project:ref:refs/heads/main`.
- The pipeline: lint → unit tests → password policy test → gitleaks (full history) → terraform fmt/validate → Trivy IaC → build → Trivy image (fails on CRITICAL) → push with the git SHA tag (immutable) → deploy.
- Deploy uploads `k8s/app/` to `s3://<bucket>/k8s/releases/<sha>/` and sends one SSM Run Command to the k3s server: `platform-deploy <sha>`. The script renders the manifests, applies them, and waits for `kubectl rollout status`. If readiness fails, it runs `kubectl rollout undo` and the job fails.
- A manual `rollback` workflow redeploys an older tag or the previous ReplicaSet image.

## Alternatives considered

- Open the Kubernetes API to GitHub runners: needs 6443 open to the internet.
- A self-hosted runner inside the VPC: one more VM to run and patch.
- Long-lived access keys in GitHub Secrets: easy, but they can leak.

## Consequences

- No inbound ports are opened for CI and no keys are stored in GitHub.
- The CI role can only send commands to the instance tagged `Role=k3s-server` and `Project=ci-dias-ayupov-0097`, only with the `AWS-RunShellScript` document.
- SSM keeps a history of every deploy command (who, when, output).

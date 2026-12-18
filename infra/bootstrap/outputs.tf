output "state_bucket" {
  value = module.tfstate.bucket_name
}

output "ecr_repository_url" {
  value = module.registry.repository_url
}

output "github_ci_role_arn" {
  value = module.github_oidc.role_arn
}

output "live_init_command" {
  value = "terraform -chdir=infra/live init -backend-config=\"bucket=${module.tfstate.bucket_name}\""
}

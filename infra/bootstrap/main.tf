data "aws_caller_identity" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id
}

module "tfstate" {
  source        = "../modules/tfstate"
  bucket_name   = "${var.prefix}-tfstate-${local.account_id}"
  force_destroy = true
}

module "registry" {
  source = "../modules/registry"
  name   = "${var.prefix}/${var.app_name}"
}

module "github_oidc" {
  source                      = "../modules/github-oidc"
  prefix                      = var.prefix
  region                      = var.region
  account_id                  = local.account_id
  github_repository           = var.github_repository
  github_repository_immutable = var.github_repository_immutable
  create_provider             = var.create_github_oidc_provider
  ecr_repository_arn          = module.registry.repository_arn
  data_bucket_name            = "${var.prefix}-data-${local.account_id}"
}

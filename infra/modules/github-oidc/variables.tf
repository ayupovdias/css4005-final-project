variable "prefix" {
  description = "Resource name prefix from the variant"
  type        = string
}

variable "region" {
  description = "AWS region"
  type        = string
}

variable "account_id" {
  description = "AWS account ID"
  type        = string
}

variable "github_repository" {
  description = "GitHub repository in owner/name form"
  type        = string
}

variable "github_repository_immutable" {
  description = "Immutable OIDC subject of the repository (owner@id/name@id), empty if GitHub sends the classic subject"
  type        = string
  default     = ""
}

variable "deploy_branch" {
  description = "Only workflows on this branch can assume the role"
  type        = string
  default     = "main"
}

variable "create_provider" {
  description = "Create the GitHub OIDC provider (false if the account already has one)"
  type        = bool
  default     = true
}

variable "ecr_repository_arn" {
  description = "ARN of the application image repository"
  type        = string
}

variable "data_bucket_name" {
  description = "Name of the platform bucket that receives release manifests"
  type        = string
}

variable "prefix" {
  description = "Resource name prefix from the variant"
  type        = string
}

variable "region" {
  description = "AWS region"
  type        = string
}

variable "owner" {
  description = "Student full name"
  type        = string
}

variable "student_id" {
  description = "Student ID"
  type        = string
}

variable "app_name" {
  description = "Application name (variant theme)"
  type        = string
}

variable "github_repository" {
  description = "GitHub repository in owner/name form, for example dias-aiupov/css4005-final-project"
  type        = string

  validation {
    condition     = can(regex("^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$", var.github_repository))
    error_message = "Use the owner/name form."
  }
}

variable "github_repository_immutable" {
  description = "Immutable OIDC subject of the repository (owner@id/name@id) when GitHub uses immutable subjects"
  type        = string
  default     = ""
}

variable "create_github_oidc_provider" {
  description = "Set to false if the AWS account already has the GitHub OIDC provider"
  type        = bool
  default     = true
}

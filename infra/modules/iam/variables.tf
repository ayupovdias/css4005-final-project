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

variable "bucket_name" {
  description = "Name of the platform bucket"
  type        = string
}

variable "ecr_repository_arn" {
  description = "ARN of the application image repository"
  type        = string
}

variable "secret_arns" {
  description = "Secrets Manager ARNs by short name"
  type        = map(string)
}

variable "metrics_namespace" {
  description = "Custom CloudWatch namespace for database metrics"
  type        = string
}

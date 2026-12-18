variable "prefix" {
  description = "Resource name prefix from the variant"
  type        = string
}

variable "app_name" {
  description = "App name, used as the certificate common name"
  type        = string
}

variable "vpc_id" {
  description = "VPC ID"
  type        = string
}

variable "public_subnet_ids" {
  description = "Public subnets in two availability zones"
  type        = list(string)
}

variable "security_group_id" {
  description = "Security group of the ALB"
  type        = string
}

variable "access_logs_bucket" {
  description = "Bucket that receives ALB access logs under alb/"
  type        = string
}

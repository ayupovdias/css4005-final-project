variable "prefix" {
  description = "Resource name prefix from the variant"
  type        = string
}

variable "region" {
  description = "AWS region"
  type        = string
}

variable "app_name" {
  description = "App name shown on the dashboard"
  type        = string
}

variable "alert_email" {
  description = "Email for alarm and budget notifications"
  type        = string
}

variable "alert_cpu_pct" {
  description = "Variant CPU alarm threshold in percent"
  type        = number
}

variable "alert_5xx_per_min" {
  description = "Variant 5xx alarm threshold per minute"
  type        = number
}

variable "latency_p95_seconds" {
  description = "p95 latency alarm threshold in seconds"
  type        = number
  default     = 1
}

variable "node_cpu_target" {
  description = "Target CPU of the agent group, drawn on the dashboard"
  type        = number
}

variable "monthly_budget_usd" {
  description = "Variant monthly budget cap"
  type        = number
}

variable "log_retention_days" {
  description = "CloudWatch log retention in days"
  type        = number
  default     = 14
}

variable "metrics_namespace" {
  description = "Custom namespace of the MySQL metrics"
  type        = string
}

variable "asg_name" {
  description = "Auto Scaling group of the k3s agents"
  type        = string
}

variable "server_instance_id" {
  description = "Instance ID of the k3s server"
  type        = string
}

variable "mysql_instance_ids" {
  description = "Instance IDs of the MySQL primary and replica"
  type        = map(string)
}

variable "alb_arn_suffix" {
  description = "ARN suffix of the ALB for CloudWatch dimensions"
  type        = string
}

variable "target_group_arn_suffix" {
  description = "ARN suffix of the target group for CloudWatch dimensions"
  type        = string
}

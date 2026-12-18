variable "prefix" {
  description = "Resource name prefix from the variant"
  type        = string
}

variable "bucket_name" {
  description = "Name of the platform bucket"
  type        = string
}

variable "backup_retention_days" {
  description = "Variant backup retention in days (snapshots and logical backups)"
  type        = number
}

variable "snapshot_interval_hours" {
  description = "Hours between EBS snapshots of the MySQL data volumes"
  type        = number

  validation {
    condition     = contains([1, 2, 3, 4, 6, 8, 12, 24], var.snapshot_interval_hours)
    error_message = "DLM supports 1, 2, 3, 4, 6, 8, 12 or 24 hours."
  }
}

variable "snapshot_tag_value" {
  description = "Value of the Snapshot tag that DLM targets"
  type        = string
}

variable "dlm_role_arn" {
  description = "Execution role of Data Lifecycle Manager"
  type        = string
}

variable "manifests_dir" {
  description = "Path to the k8s folder of the repository"
  type        = string
}

variable "noncurrent_days" {
  description = "Days to keep old versions of attachments"
  type        = number
  default     = 30
}

variable "log_retention_days" {
  description = "Days to keep ALB access logs"
  type        = number
  default     = 14
}

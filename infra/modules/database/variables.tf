variable "prefix" {
  description = "Resource name prefix from the variant"
  type        = string
}

variable "region" {
  description = "AWS region"
  type        = string
}

variable "azs" {
  description = "Availability zones: primary in the first, replica in the second"
  type        = list(string)
}

variable "subnet_ids" {
  description = "DB subnet IDs in the same order as azs"
  type        = list(string)
}

variable "primary_ip" {
  description = "Fixed private IP of the MySQL primary"
  type        = string
}

variable "replica_ip" {
  description = "Fixed private IP of the MySQL replica"
  type        = string
}

variable "app_host_mask" {
  description = "MySQL host pattern of the app tier, ip/netmask"
  type        = string
}

variable "db_host_mask" {
  description = "MySQL host pattern of the db tier, ip/netmask"
  type        = string
}

variable "ami_id" {
  description = "Ubuntu 24.04 AMI"
  type        = string
}

variable "instance_type" {
  description = "Instance type of the MySQL VMs"
  type        = string
  default     = "t3.micro"
}

variable "root_volume_size" {
  description = "OS disk size in GiB"
  type        = number
  default     = 16
}

variable "data_volume_size" {
  description = "Separate MySQL data disk size in GiB"
  type        = number
  default     = 10
}

variable "security_group_id" {
  description = "Security group of the database tier"
  type        = string
}

variable "instance_profile" {
  description = "Instance profile of the MySQL VMs"
  type        = string
}

variable "bucket_name" {
  description = "Platform bucket for logical backups"
  type        = string
}

variable "db_name" {
  description = "Application database name"
  type        = string
}

variable "password_min_length" {
  description = "Variant password policy: minimum length"
  type        = number
}

variable "password_require_symbol" {
  description = "Variant password policy: symbol required"
  type        = bool
}

variable "rto_minutes" {
  description = "Variant RTO in minutes, printed by the restore test"
  type        = number
}

variable "backup_on_calendar" {
  description = "systemd OnCalendar expression of the logical backup"
  type        = string
  default     = "hourly"
}

variable "snapshot_tag_value" {
  description = "Snapshot tag value that DLM targets"
  type        = string
}

variable "metrics_namespace" {
  description = "Custom CloudWatch namespace for MySQL metrics"
  type        = string
}

variable "log_group_mysql" {
  description = "CloudWatch log group for MySQL logs"
  type        = string
}

variable "log_group_system" {
  description = "CloudWatch log group for boot logs"
  type        = string
}

variable "secret_arns" {
  description = "Secrets Manager ARNs by short name"
  type        = map(string)
}

variable "tags" {
  description = "Common tags for root volumes"
  type        = map(string)
  default     = {}
}

variable "nat_ready" {
  description = "Private route IDs to the NAT, so instances boot after egress exists"
  type        = string
}

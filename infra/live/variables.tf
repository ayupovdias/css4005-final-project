variable "prefix" {
  description = "Variant resource_prefix, used in every name and in the Project tag"
  type        = string
}

variable "region" {
  description = "AWS region"
  type        = string
}

variable "azs" {
  description = "Two availability zones"
  type        = list(string)
}

variable "owner" {
  description = "Student full name"
  type        = string
}

variable "student_id" {
  description = "Student ID"
  type        = string
}

variable "theme" {
  description = "Variant theme"
  type        = string
}

variable "app_name" {
  description = "APP_NAME of the app, derived from the theme"
  type        = string
}

variable "vpc_cidr" {
  description = "Variant vpc_cidr"
  type        = string
}

variable "traffic_pattern" {
  description = "Variant traffic_pattern"
  type        = string

  validation {
    condition     = contains(["steady", "spiky", "scheduled-peaks"], var.traffic_pattern)
    error_message = "traffic_pattern must be steady, spiky or scheduled-peaks."
  }
}

variable "rpo_hours" {
  description = "Variant RPO in hours"
  type        = number
}

variable "rto_minutes" {
  description = "Variant RTO in minutes"
  type        = number
}

variable "monthly_budget_usd" {
  description = "Variant monthly budget cap in USD"
  type        = number
}

variable "db_engine" {
  description = "Variant database engine"
  type        = string

  validation {
    condition     = var.db_engine == "mysql"
    error_message = "This platform implements the mysql variant."
  }
}

variable "clickhouse_required" {
  description = "Variant clickhouse_required"
  type        = bool

  validation {
    condition     = var.clickhouse_required == false
    error_message = "This platform implements the variant without ClickHouse."
  }
}

variable "cluster_type" {
  description = "Variant cluster"
  type        = string

  validation {
    condition     = var.cluster_type == "k3s-on-autoscaled-vms"
    error_message = "This platform implements k3s-on-autoscaled-vms."
  }
}

variable "hpa_cpu_target" {
  description = "Variant hpa_cpu_target in percent"
  type        = number
}

variable "password_min_length" {
  description = "Variant password_min_length"
  type        = number

  validation {
    condition     = var.password_min_length >= 12 && var.password_min_length <= 16
    error_message = "The variant allows 12 to 16."
  }
}

variable "password_require_symbol" {
  description = "Variant password_require_symbol"
  type        = bool
}

variable "alert_cpu_pct" {
  description = "Variant alert_cpu_pct"
  type        = number
}

variable "alert_5xx_per_min" {
  description = "Variant alert_5xx_per_min"
  type        = number
}

variable "backup_retention_days" {
  description = "Variant backup_retention_days"
  type        = number
}

variable "alert_email" {
  description = "Email for alarms and budget alerts, passed as TF_VAR_alert_email so it is not in git"
  type        = string

  validation {
    condition     = can(regex("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$", var.alert_email))
    error_message = "Set TF_VAR_alert_email to a valid email address."
  }
}

variable "namespace" {
  description = "Kubernetes namespace of the app"
  type        = string
  default     = "thesis"
}

variable "db_name" {
  description = "MySQL database of the app"
  type        = string
  default     = "thesis"
}

variable "nat_mode" {
  description = "instance (NAT instance, cheap) or gateway (NAT Gateway)"
  type        = string
  default     = "instance"
}

variable "nat_instance_type" {
  description = "Instance type of the NAT instance"
  type        = string
  default     = "t3.nano"
}

variable "server_instance_type" {
  description = "Instance type of the k3s server"
  type        = string
  default     = "t3.small"
}

variable "agent_instance_type" {
  description = "Instance type of the k3s agents"
  type        = string
  default     = "t3.small"
}

variable "agent_min_size" {
  description = "Minimum k3s agents"
  type        = number
  default     = 2
}

variable "agent_max_size" {
  description = "Maximum k3s agents"
  type        = number
  default     = 4
}

variable "node_cpu_target" {
  description = "Target average CPU of the agent group"
  type        = number
  default     = 60
}

variable "db_instance_type" {
  description = "Instance type of the MySQL VMs"
  type        = string
  default     = "t3.micro"
}

variable "snapshot_interval_hours" {
  description = "Hours between snapshots of the MySQL data disks, must be below the RPO"
  type        = number
  default     = 2
}

variable "logical_backup_schedule" {
  description = "systemd OnCalendar of the mysqldump backup"
  type        = string
  default     = "hourly"
}

variable "log_retention_days" {
  description = "Retention of CloudWatch logs and ALB access logs"
  type        = number
  default     = 14
}

variable "k3s_channel" {
  description = "k3s release channel"
  type        = string
  default     = "stable"
}

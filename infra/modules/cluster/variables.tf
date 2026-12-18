variable "prefix" {
  description = "Resource name prefix from the variant"
  type        = string
}

variable "region" {
  description = "AWS region"
  type        = string
}

variable "ami_id" {
  description = "Ubuntu 24.04 AMI"
  type        = string
}

variable "root_device_name" {
  description = "Root device name of the AMI"
  type        = string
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

variable "root_volume_size" {
  description = "OS disk size in GiB"
  type        = number
  default     = 20
}

variable "app_subnet_ids" {
  description = "Private app subnets, one per availability zone"
  type        = list(string)
}

variable "server_ip" {
  description = "Fixed private IP of the k3s server"
  type        = string
}

variable "security_group_id" {
  description = "Security group of the k3s nodes"
  type        = string
}

variable "server_instance_profile" {
  description = "Instance profile of the k3s server"
  type        = string
}

variable "agent_instance_profile" {
  description = "Instance profile of the k3s agents"
  type        = string
}

variable "target_group_arn" {
  description = "ALB target group of the Traefik ingress"
  type        = string
}

variable "agent_min_size" {
  description = "Minimum number of agents (one per zone or more)"
  type        = number
  default     = 2
}

variable "agent_max_size" {
  description = "Maximum number of agents"
  type        = number
  default     = 4
}

variable "node_cpu_target" {
  description = "Target average CPU of the agent group (target tracking)"
  type        = number
}

variable "k3s_channel" {
  description = "k3s release channel of the server, agents copy the exact server version"
  type        = string
  default     = "stable"
}

variable "bucket_name" {
  description = "Platform bucket with manifests and attachments"
  type        = string
}

variable "ecr_repository_url" {
  description = "ECR repository URL of the app image"
  type        = string
}

variable "ecr_repository_name" {
  description = "ECR repository name of the app image"
  type        = string
}

variable "secret_arns" {
  description = "Secrets Manager ARNs by short name"
  type        = map(string)
}

variable "db_primary_ip" {
  description = "Private IP of the MySQL primary"
  type        = string
}

variable "db_replica_ip" {
  description = "Private IP of the MySQL replica"
  type        = string
}

variable "db_name" {
  description = "Application database name"
  type        = string
}

variable "app_namespace" {
  description = "Kubernetes namespace of the app"
  type        = string
}

variable "app_name" {
  description = "App and Deployment name"
  type        = string
}

variable "vpc_cidr" {
  description = "VPC CIDR, trusted for X-Forwarded headers"
  type        = string
}

variable "hpa_cpu_target" {
  description = "Variant HPA CPU target in percent"
  type        = number
}

variable "hpa_min_replicas" {
  description = "HPA minimum replicas"
  type        = number
  default     = 2
}

variable "hpa_max_replicas" {
  description = "HPA maximum replicas"
  type        = number
  default     = 6
}

variable "password_min_length" {
  description = "Variant password policy: minimum length"
  type        = number
}

variable "password_require_symbol" {
  description = "Variant password policy: symbol required"
  type        = bool
}

variable "presign_expires" {
  description = "Lifetime of presigned attachment URLs in seconds"
  type        = number
  default     = 300
}

variable "grafana_node_port" {
  description = "NodePort of Grafana, reached through SSM port forwarding"
  type        = number
  default     = 30300
}

variable "log_group_app" {
  description = "CloudWatch log group of the app pods"
  type        = string
}

variable "log_group_ingress" {
  description = "CloudWatch log group of the Traefik access logs"
  type        = string
}

variable "log_group_system" {
  description = "CloudWatch log group of boot logs"
  type        = string
}

variable "manifest_count" {
  description = "Number of manifests uploaded to S3 (creates the dependency)"
  type        = number
}

variable "tags" {
  description = "Common tags for agents and root volumes"
  type        = map(string)
  default     = {}
}

variable "nat_ready" {
  description = "Private route IDs to the NAT, so instances boot after egress exists"
  type        = string
}

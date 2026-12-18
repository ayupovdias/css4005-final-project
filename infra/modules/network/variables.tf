variable "prefix" {
  description = "Resource name prefix from the variant"
  type        = string
}

variable "region" {
  description = "AWS region"
  type        = string
}

variable "vpc_cidr" {
  description = "VPC CIDR from the variant (a /16)"
  type        = string

  validation {
    condition     = can(cidrnetmask(var.vpc_cidr)) && endswith(var.vpc_cidr, "/16")
    error_message = "The VPC CIDR must be a valid /16 block."
  }
}

variable "azs" {
  description = "Two availability zones"
  type        = list(string)

  validation {
    condition     = length(var.azs) == 2
    error_message = "Exactly two availability zones are expected."
  }
}

variable "nat_mode" {
  description = "instance (cheap NAT instance) or gateway (managed NAT Gateway)"
  type        = string
  default     = "instance"

  validation {
    condition     = contains(["instance", "gateway"], var.nat_mode)
    error_message = "nat_mode must be instance or gateway."
  }
}

variable "nat_instance_type" {
  description = "Instance type of the NAT instance"
  type        = string
  default     = "t3.nano"
}

variable "ami_id" {
  description = "Ubuntu AMI for the NAT instance"
  type        = string
}

variable "nat_instance_profile" {
  description = "Instance profile of the NAT instance (SSM only)"
  type        = string
}

variable "tags" {
  description = "Common tags for resources that do not inherit provider default tags"
  type        = map(string)
  default     = {}
}

variable "bucket_name" {
  description = "Name of the bucket that stores Terraform state"
  type        = string
}

variable "force_destroy" {
  description = "Allow terraform destroy to delete a bucket that still has state versions"
  type        = bool
  default     = false
}

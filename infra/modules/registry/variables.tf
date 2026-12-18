variable "name" {
  description = "ECR repository name"
  type        = string
}

variable "keep_images" {
  description = "How many images to keep"
  type        = number
  default     = 30
}

variable "force_delete" {
  description = "Delete the repository even if it still has images"
  type        = bool
  default     = true
}

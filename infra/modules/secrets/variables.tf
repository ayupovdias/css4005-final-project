variable "prefix" {
  description = "Resource name prefix from the variant"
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

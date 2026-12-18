terraform {
  required_version = ">= 1.11.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

provider "aws" {
  region = var.region

  default_tags {
    tags = {
      Project   = var.prefix
      Owner     = var.owner
      StudentId = var.student_id
      Course    = "CSS4005"
      ManagedBy = "terraform"
      Stack     = "bootstrap"
    }
  }
}

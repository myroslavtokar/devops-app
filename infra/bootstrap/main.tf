# Bootstrap: creates the S3 bucket that stores Terraform state for infra/.
#
# Chicken-and-egg: the main config keeps its state in S3, but that bucket must exist
# before the main config can run. So this small config is applied ONCE with LOCAL state
# (infra/bootstrap/terraform.tfstate, ignored by Git) and then rarely touched again.

terraform {
  required_version = ">= 1.10"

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
      Project   = var.project
      ManagedBy = "terraform"
      Stack     = "bootstrap"
    }
  }
}

variable "region" {
  description = "AWS region for the state bucket"
  type        = string
  default     = "eu-central-1"
}

variable "project" {
  description = "Project name, used as a prefix for resource names"
  type        = string
  default     = "devops-app"
}

# Account ID makes the bucket name globally unique (S3 names are shared by all AWS accounts).
data "aws_caller_identity" "current" {}

resource "aws_s3_bucket" "tfstate" {
  bucket = "${var.project}-tfstate-${data.aws_caller_identity.current.account_id}"

  # Losing state = Terraform forgets what it manages. Protect the bucket from `terraform destroy`.
  lifecycle {
    prevent_destroy = true
  }
}

# Versioning: every state write is a new object version -> a broken/overwritten state can be restored.
resource "aws_s3_bucket_versioning" "tfstate" {
  bucket = aws_s3_bucket.tfstate.id

  versioning_configuration {
    status = "Enabled"
  }
}

# State can contain secrets (e.g. DB passwords) -> encrypt at rest.
resource "aws_s3_bucket_server_side_encryption_configuration" "tfstate" {
  bucket = aws_s3_bucket.tfstate.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

# State must never be public.
resource "aws_s3_bucket_public_access_block" "tfstate" {
  bucket = aws_s3_bucket.tfstate.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

output "state_bucket" {
  description = "Put this value into infra/backend.tf -> bucket"
  value       = aws_s3_bucket.tfstate.bucket
}

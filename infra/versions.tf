# Pin Terraform and provider versions so `plan` gives the same result on every machine and in CI.
# Exact provider versions are recorded in .terraform.lock.hcl (committed to Git).
terraform {
  required_version = ">= 1.10" # 1.10+ is needed for S3 native state locking (use_lockfile)

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

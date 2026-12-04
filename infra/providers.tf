provider "aws" {
  region = var.region

  # Tags added to EVERY resource: shows in the console/billing what belongs to this project
  # and that it is managed by Terraform (= do not edit by hand).
  default_tags {
    tags = {
      Project     = var.project
      Environment = var.environment
      ManagedBy   = "terraform"
    }
  }
}

# The AZs available in the region; we take the first N for the subnets.
data "aws_availability_zones" "available" {
  state = "available"
}

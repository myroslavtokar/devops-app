# Shared values computed once and reused in all other files.
locals {
  # dev resources look like: devops-app-dev-vpc, devops-app-dev-alb-sg, ...
  name_prefix = "${var.project}-${var.environment}"

  # e.g. ["eu-central-1a", "eu-central-1b"]
  azs = slice(data.aws_availability_zones.available.names, 0, var.az_count)
}

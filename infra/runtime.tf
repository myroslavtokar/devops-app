# Runtime skeleton: resources that cost nothing (or cents) while idle.
# Session 04 adds the ALB, task definition and ECS service on top of these.

# Registry for the app's Docker images (Session 05 pushes images here).
resource "aws_ecr_repository" "app" {
  name = "${local.name_prefix}-app"

  # IMMUTABLE: a tag (e.g. git SHA) can never be overwritten with different content.
  # This is what makes "deploy version X" and "rollback to version Y" trustworthy.
  image_tag_mutability = "IMMUTABLE"

  image_scanning_configuration {
    scan_on_push = true # basic CVE scan for every pushed image
  }

  # dev only: allows `terraform destroy` even if images exist.
  force_delete = var.environment != "prod"
}

# Keep storage cost bounded: only the last 20 images are kept.
resource "aws_ecr_lifecycle_policy" "app" {
  repository = aws_ecr_repository.app.name

  policy = jsonencode({
    rules = [{
      rulePriority = 1
      description  = "Keep last 20 images"
      selection = {
        tagStatus   = "any"
        countType   = "imageCountMoreThan"
        countNumber = 20
      }
      action = { type = "expire" }
    }]
  })
}

# Logical group for ECS services. With Fargate the cluster itself has no servers and no cost.
resource "aws_ecs_cluster" "main" {
  name = "${local.name_prefix}-cluster"

  setting {
    name  = "containerInsights"
    value = "disabled" # extra CloudWatch cost; revisit in Session 10 (monitoring)
  }
}

# Where container stdout/stderr will go. Explicit retention, otherwise logs are kept (and billed) forever.
resource "aws_cloudwatch_log_group" "app" {
  name              = "/ecs/${local.name_prefix}-app"
  retention_in_days = 14
}

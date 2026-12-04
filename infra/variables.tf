# Everything that may differ between environments (dev/prod) or teams is a variable,
# not a hardcoded value inside resources. Defaults are the values for this project's dev environment.

variable "region" {
  description = "AWS region"
  type        = string
  default     = "eu-central-1"
}

variable "project" {
  description = "Project name, used as a prefix for resource names"
  type        = string
  default     = "devops-app"
}

variable "environment" {
  description = "Environment name (dev, prod, ...)"
  type        = string
  default     = "dev"
}

variable "vpc_cidr" {
  description = "IP range of the whole VPC"
  type        = string
  default     = "10.0.0.0/16"
}

variable "az_count" {
  description = "How many Availability Zones to spread subnets across (ALB and RDS subnet groups need at least 2)"
  type        = number
  default     = 2

  validation {
    condition     = var.az_count >= 2 && var.az_count <= 3
    error_message = "az_count must be 2 or 3."
  }
}

variable "app_port" {
  description = "Port the Next.js container listens on"
  type        = number
  default     = 3000
}

variable "db_port" {
  description = "PostgreSQL port"
  type        = number
  default     = 5432
}

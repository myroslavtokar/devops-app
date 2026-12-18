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

# ---------- Paid-resource toggles (Session 03) ----------
# Paid resources are created only for a work session and removed afterwards by flipping the toggle
# back to false. The free skeleton (VPC, subnets, SGs, ECR, ...) is never touched by these toggles.
#
#   terraform plan -out=tfplan -var enable_database=true -var enable_db_tunnel=true

variable "enable_database" {
  description = "Create the RDS PostgreSQL instance (paid: ~$0.02/h + storage)"
  type        = bool
  default     = false
}

variable "enable_db_tunnel" {
  description = "Create the temporary admin host for SSM port forwarding to RDS (paid: ~$0.01/h). Requires enable_database"
  type        = bool
  default     = false

  validation {
    condition     = !var.enable_db_tunnel || var.enable_database
    error_message = "enable_db_tunnel = true makes sense only with enable_database = true."
  }
}

# ---------- Database ----------

variable "db_engine_version" {
  description = "PostgreSQL major version. Same major as local docker-compose (16) -> dev/prod parity"
  type        = string
  default     = "16"
}

variable "db_instance_class" {
  description = "RDS instance size. Smallest Graviton class for dev"
  type        = string
  default     = "db.t4g.micro"
}

variable "db_allocated_storage" {
  description = "Storage in GiB (20 is the gp3 minimum)"
  type        = number
  default     = 20
}

variable "db_name" {
  description = "Database created inside the instance"
  type        = string
  default     = "app"
}

variable "db_username" {
  description = "Master user name (not a secret; the password is generated and stored by RDS in Secrets Manager)"
  type        = string
  default     = "app_admin"
}

# Outputs = values other people, pipelines or later sessions need without opening the console.
# Read them with: terraform output

output "vpc_id" {
  value = aws_vpc.main.id
}

output "availability_zones" {
  value = local.azs
}

output "public_subnet_ids" {
  value = aws_subnet.public[*].id
}

output "private_app_subnet_ids" {
  value = aws_subnet.private_app[*].id
}

output "private_db_subnet_ids" {
  value = aws_subnet.private_db[*].id
}

output "security_group_ids" {
  value = {
    alb = aws_security_group.alb.id
    app = aws_security_group.app.id
    db  = aws_security_group.db.id
  }
}

output "ecr_repository_url" {
  description = "docker push target for Session 05"
  value       = aws_ecr_repository.app.repository_url
}

output "ecs_cluster_name" {
  value = aws_ecs_cluster.main.name
}

output "app_log_group" {
  value = aws_cloudwatch_log_group.app.name
}

output "db_subnet_group_name" {
  value = aws_db_subnet_group.main.name
}

# ---------- Database (null while enable_database = false) ----------
# Connection config WITHOUT the secret value: host/port/db/user are not secrets,
# the password lives only in Secrets Manager (db_master_secret_arn).

output "db_address" {
  description = "RDS endpoint DNS name (resolves to a private IP)"
  value       = one(aws_db_instance.main[*].address)
}

output "db_port" {
  value = var.db_port
}

output "db_name" {
  value = var.db_name
}

output "db_username" {
  value = var.db_username
}

output "db_master_secret_arn" {
  description = "Secrets Manager secret (JSON: username, password) created and managed by RDS"
  value       = one(aws_db_instance.main[*].master_user_secret[0].secret_arn)
}

output "db_tunnel_instance_id" {
  description = "Target for SSM port forwarding (null while enable_db_tunnel = false)"
  value       = one(aws_instance.db_tunnel[*].id)
}

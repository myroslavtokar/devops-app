# Database layer.
#
# DB subnet group (free, always exists): tells RDS which subnets it may place the database in.
# Only the private DB subnets -> the database can never get an address in a public subnet.
resource "aws_db_subnet_group" "main" {
  name        = "${local.name_prefix}-db-subnets"
  description = "Private DB subnets for RDS PostgreSQL"
  subnet_ids  = aws_subnet.private_db[*].id

  tags = { Name = "${local.name_prefix}-db-subnets" }
}

# RDS PostgreSQL (paid). Exists only while var.enable_database = true.
# count = 0 -> resource is destroyed, count = 1 -> created. The skeleton above is not affected.
resource "aws_db_instance" "main" {
  count = var.enable_database ? 1 : 0

  identifier     = "${local.name_prefix}-postgres"
  engine         = "postgres"
  engine_version = var.db_engine_version
  instance_class = var.db_instance_class

  allocated_storage = var.db_allocated_storage
  storage_type      = "gp3"
  storage_encrypted = true # encryption at rest (AWS-managed KMS key, no extra cost)

  db_name  = var.db_name
  username = var.db_username
  port     = var.db_port

  # No password in code, tfvars or Terraform state: RDS generates it and keeps it in
  # Secrets Manager (secret name "rds!db-..."), and can rotate it. Consumers read it from there.
  manage_master_user_password = true

  # ---- Network path: private only ----
  db_subnet_group_name   = aws_db_subnet_group.main.name
  vpc_security_group_ids = [aws_security_group.db.id] # 5432 only from app-sg (+ tunnel-sg when enabled)
  publicly_accessible    = false                      # no public IP; DNS name resolves to a private 10.0.20.x/21.x address

  # ---- Cost: dev sizing ----
  multi_az                     = false # single AZ; prod would use true (standby in the 2nd AZ)
  performance_insights_enabled = false
  monitoring_interval          = 0
  backup_retention_period      = 1 # keep automated backups minimal (backup storage up to DB size is free)

  # ---- Lifecycle for a create-for-session / destroy-after database ----
  # dev only: data is throwaway (migrations + seed recreate it). In prod: final snapshot + deletion protection.
  skip_final_snapshot        = var.environment != "prod"
  deletion_protection        = var.environment == "prod"
  apply_immediately          = var.environment != "prod"
  auto_minor_version_upgrade = true

  tags = { Name = "${local.name_prefix}-postgres" }
}

# Temporary admin path to the private database (paid, exists only while var.enable_db_tunnel = true).
#
# Why: RDS is private (no public IP, db-sg allows 5432 only from inside the VPC). Until the app runs
# in ECS (Session 04), a developer needs a controlled way to run migrations/seed and to check that
# the Backend can talk to the managed database.
#
#   laptop ──HTTPS (AWS API, IAM auth)──> SSM ──> tunnel host (public subnet) ──TCP 5432──> RDS
#   localhost:15432 ................................................................> RDS:5432
#
# What makes it safe:
#   - the host has NO inbound rules at all: no SSH, no open port. The SSM agent on it opens an
#     outbound HTTPS connection to AWS; sessions are started via the AWS API with IAM credentials
#     and are logged in CloudTrail.
#   - db-sg allows 5432 from tunnel-sg only while this file's resources exist.
#   - turned off with enable_db_tunnel = false -> host, role, SG and DB rule are removed.
#
# Public subnet + public IP (not private subnet) because private subnets have no route to the
# Internet (no NAT, no VPC endpoints yet), and the SSM agent must reach the SSM service.

locals {
  tunnel_count = var.enable_db_tunnel ? 1 : 0
}

# Latest Amazon Linux 2023 (ARM, for t4g) — SSM agent is preinstalled.
data "aws_ssm_parameter" "al2023_arm64" {
  name = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-arm64"
}

# ---------- Identity: what the host may do in AWS ----------

resource "aws_iam_role" "db_tunnel" {
  count = local.tunnel_count

  name = "${local.name_prefix}-db-tunnel-role"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "ec2.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

# Only what the SSM agent needs to register and carry sessions. No access to secrets or RDS API.
resource "aws_iam_role_policy_attachment" "db_tunnel_ssm" {
  count = local.tunnel_count

  role       = aws_iam_role.db_tunnel[0].name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_instance_profile" "db_tunnel" {
  count = local.tunnel_count

  name = "${local.name_prefix}-db-tunnel-profile"
  role = aws_iam_role.db_tunnel[0].name
}

# ---------- Network: no inbound, outbound only where needed ----------

resource "aws_security_group" "db_tunnel" {
  count = local.tunnel_count

  name        = "${local.name_prefix}-db-tunnel-sg"
  description = "SSM tunnel host: no inbound; outbound to SSM (443) and RDS (5432)"
  vpc_id      = aws_vpc.main.id

  tags = { Name = "${local.name_prefix}-db-tunnel-sg" }
}

resource "aws_vpc_security_group_egress_rule" "db_tunnel_https" {
  count = local.tunnel_count

  security_group_id = aws_security_group.db_tunnel[0].id
  description       = "SSM agent to AWS SSM API (HTTPS)"
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
}

resource "aws_vpc_security_group_egress_rule" "db_tunnel_to_db" {
  count = local.tunnel_count

  security_group_id            = aws_security_group.db_tunnel[0].id
  description                  = "To PostgreSQL"
  referenced_security_group_id = aws_security_group.db.id
  ip_protocol                  = "tcp"
  from_port                    = var.db_port
  to_port                      = var.db_port
}

# The only change to the DB firewall: a second, temporary consumer.
resource "aws_vpc_security_group_ingress_rule" "db_from_tunnel" {
  count = local.tunnel_count

  security_group_id            = aws_security_group.db.id
  description                  = "PostgreSQL from SSM tunnel host (temporary admin path)"
  referenced_security_group_id = aws_security_group.db_tunnel[0].id
  ip_protocol                  = "tcp"
  from_port                    = var.db_port
  to_port                      = var.db_port
}

# ---------- The host ----------

resource "aws_instance" "db_tunnel" {
  count = local.tunnel_count

  ami                         = data.aws_ssm_parameter.al2023_arm64.insecure_value # public AMI id, not a secret
  instance_type               = "t4g.nano"
  subnet_id                   = aws_subnet.public[0].id
  associate_public_ip_address = true # outbound only (SG has no inbound rules)
  vpc_security_group_ids      = [aws_security_group.db_tunnel[0].id]
  iam_instance_profile        = aws_iam_instance_profile.db_tunnel[0].name

  metadata_options {
    http_tokens = "required" # IMDSv2 only
  }

  root_block_device {
    encrypted = true
  }

  # A new AMI version must not force replacement of a running host in the middle of a session.
  lifecycle {
    ignore_changes = [ami]
  }

  tags = { Name = "${local.name_prefix}-db-tunnel" }
}

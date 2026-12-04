# Network skeleton: one VPC with three tiers of subnets in each AZ.
#
#   10.0.0.0/16 VPC
#   ├─ public      10.0.0.0/24,  10.0.1.0/24   -> ALB (+ NAT later). Route 0.0.0.0/0 -> Internet Gateway
#   ├─ private app 10.0.10.0/24, 10.0.11.0/24  -> ECS tasks. No public IPs, no inbound route from Internet
#   └─ private db  10.0.20.0/24, 10.0.21.0/24  -> RDS. Only local VPC routing
#
# cidrsubnet(vpc_cidr, 8, N) cuts /24 number N out of the /16.

resource "aws_vpc" "main" {
  cidr_block           = var.vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true # needed so the RDS endpoint name resolves inside the VPC

  tags = { Name = "${local.name_prefix}-vpc" }
}

# The VPC's door to the Internet. Only subnets whose route table points here are "public".
resource "aws_internet_gateway" "main" {
  vpc_id = aws_vpc.main.id

  tags = { Name = "${local.name_prefix}-igw" }
}

# ---------- Public subnets ----------

resource "aws_subnet" "public" {
  count = var.az_count

  vpc_id            = aws_vpc.main.id
  cidr_block        = cidrsubnet(var.vpc_cidr, 8, count.index)
  availability_zone = local.azs[count.index]

  tags = {
    Name = "${local.name_prefix}-public-${local.azs[count.index]}"
    Tier = "public"
  }
}

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.main.id

  # This route is what makes a subnet public.
  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.main.id
  }

  tags = { Name = "${local.name_prefix}-public-rt" }
}

resource "aws_route_table_association" "public" {
  count = var.az_count

  subnet_id      = aws_subnet.public[count.index].id
  route_table_id = aws_route_table.public.id
}

# ---------- Private app subnets ----------

resource "aws_subnet" "private_app" {
  count = var.az_count

  vpc_id            = aws_vpc.main.id
  cidr_block        = cidrsubnet(var.vpc_cidr, 8, 10 + count.index)
  availability_zone = local.azs[count.index]

  tags = {
    Name = "${local.name_prefix}-private-app-${local.azs[count.index]}"
    Tier = "private-app"
  }
}

# No 0.0.0.0/0 route yet -> no Internet access in either direction.
# Session 04: ECS tasks must pull images from ECR and call Stripe, so a NAT Gateway
# (or VPC endpoints) will be added here. Not created now because NAT costs ~$35/month even idle.
resource "aws_route_table" "private_app" {
  vpc_id = aws_vpc.main.id

  tags = { Name = "${local.name_prefix}-private-app-rt" }
}

resource "aws_route_table_association" "private_app" {
  count = var.az_count

  subnet_id      = aws_subnet.private_app[count.index].id
  route_table_id = aws_route_table.private_app.id
}

# ---------- Private DB subnets ----------

resource "aws_subnet" "private_db" {
  count = var.az_count

  vpc_id            = aws_vpc.main.id
  cidr_block        = cidrsubnet(var.vpc_cidr, 8, 20 + count.index)
  availability_zone = local.azs[count.index]

  tags = {
    Name = "${local.name_prefix}-private-db-${local.azs[count.index]}"
    Tier = "private-db"
  }
}

# Database never needs the Internet: only the implicit "local" route inside the VPC.
resource "aws_route_table" "private_db" {
  vpc_id = aws_vpc.main.id

  tags = { Name = "${local.name_prefix}-private-db-rt" }
}

resource "aws_route_table_association" "private_db" {
  count = var.az_count

  subnet_id      = aws_subnet.private_db[count.index].id
  route_table_id = aws_route_table.private_db.id
}

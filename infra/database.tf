# DB skeleton: tells RDS which subnets it may place the database in.
# Only the private DB subnets -> the database can never get an address in a public subnet.
# The RDS instance itself is created in Session 03 (it costs money from the first minute).
resource "aws_db_subnet_group" "main" {
  name        = "${local.name_prefix}-db-subnets"
  description = "Private DB subnets for RDS PostgreSQL"
  subnet_ids  = aws_subnet.private_db[*].id

  tags = { Name = "${local.name_prefix}-db-subnets" }
}

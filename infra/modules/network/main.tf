# Network baseline — a public edge tier and a private data tier in two AZs.
#
# There is no NAT gateway by decision: the instance lives in a public subnet
# with an Elastic IP, and the database never talks to the internet.

locals {
  # Public subnets take 10.20.0.0/24, 10.20.1.0/24, ...; the data tier starts
  # at 10.20.10.0/24, so either tier can grow without renumbering.
  public_subnets = { for i, az in var.availability_zones : az => cidrsubnet(var.vpc_cidr, 8, i) }
  data_subnets   = { for i, az in var.availability_zones : az => cidrsubnet(var.vpc_cidr, 8, i + 10) }

  postgres_port = 5432
}

resource "aws_vpc" "this" {
  cidr_block           = var.vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true
  tags                 = merge(var.tags, { Name = "${var.name}-vpc" })
}

# The default security group cannot be deleted. Adopting it without rules
# removes the built-in "members may talk to each other, egress anywhere".
resource "aws_default_security_group" "this" {
  vpc_id = aws_vpc.this.id
  tags   = merge(var.tags, { Name = "${var.name}-default-unused" })
}

# --- Subnets and routing -----------------------------------------------------
resource "aws_internet_gateway" "this" {
  vpc_id = aws_vpc.this.id
  tags   = merge(var.tags, { Name = "${var.name}-igw" })
}

resource "aws_subnet" "public" {
  for_each = local.public_subnets

  vpc_id                  = aws_vpc.this.id
  availability_zone       = each.key
  cidr_block              = each.value
  map_public_ip_on_launch = true
  tags                    = merge(var.tags, { Name = "${var.name}-public-${each.key}", Tier = "edge" })
}

resource "aws_subnet" "data" {
  for_each = local.data_subnets

  vpc_id            = aws_vpc.this.id
  availability_zone = each.key
  cidr_block        = each.value
  tags              = merge(var.tags, { Name = "${var.name}-data-${each.key}", Tier = "data" })
}

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.this.id
  tags   = merge(var.tags, { Name = "${var.name}-public" })
}

resource "aws_route" "public_internet" {
  route_table_id         = aws_route_table.public.id
  destination_cidr_block = "0.0.0.0/0"
  gateway_id             = aws_internet_gateway.this.id
}

resource "aws_route_table_association" "public" {
  for_each = aws_subnet.public

  subnet_id      = each.value.id
  route_table_id = aws_route_table.public.id
}

# Only the implicit local route: the data tier has no path to the internet.
resource "aws_route_table" "data" {
  vpc_id = aws_vpc.this.id
  tags   = merge(var.tags, { Name = "${var.name}-data" })
}

resource "aws_route_table_association" "data" {
  for_each = aws_subnet.data

  subnet_id      = each.value.id
  route_table_id = aws_route_table.data.id
}

# --- Security groups ---------------------------------------------------------
# Security groups are stateful, so replies need no rules of their own. In
# particular, the edge group needs no ingress on 5432: the instance opens the
# connection to the database, never the other way round.
#
# There is no rule for port 22. Administration goes through SSM, which only
# needs egress on 443.
resource "aws_security_group" "edge" {
  name        = "${var.name}-edge"
  description = "Public entry point: HTTP and HTTPS only"
  vpc_id      = aws_vpc.this.id
  tags        = merge(var.tags, { Name = "${var.name}-edge" })
}

resource "aws_vpc_security_group_ingress_rule" "edge" {
  for_each = { http = 80, https = 443 }

  security_group_id = aws_security_group.edge.id
  description       = "${each.key} from the internet"
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "tcp"
  from_port         = each.value
  to_port           = each.value
  tags              = merge(var.tags, { Name = "${var.name}-edge-in-${each.key}" })
}

resource "aws_vpc_security_group_egress_rule" "edge" {
  for_each = { http = 80, https = 443 }

  security_group_id = aws_security_group.edge.id
  description       = "${each.key} to the internet"
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "tcp"
  from_port         = each.value
  to_port           = each.value
  tags              = merge(var.tags, { Name = "${var.name}-edge-out-${each.key}" })
}

resource "aws_vpc_security_group_egress_rule" "edge_to_db" {
  security_group_id            = aws_security_group.edge.id
  description                  = "PostgreSQL to the database"
  referenced_security_group_id = aws_security_group.db.id
  ip_protocol                  = "tcp"
  from_port                    = local.postgres_port
  to_port                      = local.postgres_port
  tags                         = merge(var.tags, { Name = "${var.name}-edge-out-postgres" })
}

# No egress rule: Terraform removes the allow-all rule AWS adds by default.
resource "aws_security_group" "db" {
  name        = "${var.name}-db"
  description = "PostgreSQL from the edge security group only"
  vpc_id      = aws_vpc.this.id
  tags        = merge(var.tags, { Name = "${var.name}-db" })
}

resource "aws_vpc_security_group_ingress_rule" "db_from_edge" {
  security_group_id            = aws_security_group.db.id
  description                  = "PostgreSQL from the edge security group"
  referenced_security_group_id = aws_security_group.edge.id
  ip_protocol                  = "tcp"
  from_port                    = local.postgres_port
  to_port                      = local.postgres_port
  tags                         = merge(var.tags, { Name = "${var.name}-db-in-postgres" })
}

# --- Network ACL on the edge -------------------------------------------------
# A second, coarser layer, and the only place in a VPC where a deny can be
# expressed. Rule numbers below 100 are left free for the automatic block of
# phase 6. The rules are separate resources so that entries added at run time
# are not reverted by the next apply.
#
# NACLs are stateless, hence the ephemeral ranges for the return traffic. The
# outbound range also covers 5432 to the data tier.
resource "aws_network_acl" "edge" {
  vpc_id     = aws_vpc.this.id
  subnet_ids = [for s in aws_subnet.public : s.id]
  tags       = merge(var.tags, { Name = "${var.name}-edge" })
}

locals {
  edge_acl_ports = {
    http      = { number = 100, from = 80, to = 80 }
    https     = { number = 110, from = 443, to = 443 }
    ephemeral = { number = 120, from = 1024, to = 65535 }
  }
}

resource "aws_network_acl_rule" "edge_in" {
  for_each = local.edge_acl_ports

  network_acl_id = aws_network_acl.edge.id
  rule_number    = each.value.number
  egress         = false
  protocol       = "tcp"
  rule_action    = "allow"
  cidr_block     = "0.0.0.0/0"
  from_port      = each.value.from
  to_port        = each.value.to
}

resource "aws_network_acl_rule" "edge_out" {
  for_each = local.edge_acl_ports

  network_acl_id = aws_network_acl.edge.id
  rule_number    = each.value.number
  egress         = true
  protocol       = "tcp"
  rule_action    = "allow"
  cidr_block     = "0.0.0.0/0"
  from_port      = each.value.from
  to_port        = each.value.to
}

# "Fragmentation needed" (type 3, code 4). Without it path MTU discovery fails
# and large responses hang for clients behind a smaller MTU.
resource "aws_network_acl_rule" "edge_in_pmtud" {
  network_acl_id = aws_network_acl.edge.id
  rule_number    = 130
  egress         = false
  protocol       = "icmp"
  rule_action    = "allow"
  cidr_block     = "0.0.0.0/0"
  icmp_type      = 3
  icmp_code      = 4
}

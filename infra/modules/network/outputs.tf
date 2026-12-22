output "vpc_id" {
  description = "ID of the VPC."
  value       = aws_vpc.this.id
}

output "public_subnet_ids" {
  description = "Public subnet IDs, keyed by availability zone."
  value       = { for az, s in aws_subnet.public : az => s.id }
}

output "data_subnet_ids" {
  description = "Private data-tier subnet IDs, keyed by availability zone."
  value       = { for az, s in aws_subnet.data : az => s.id }
}

output "edge_security_group_id" {
  description = "Security group of the public entry point."
  value       = aws_security_group.edge.id
}

output "db_security_group_id" {
  description = "Security group of the database."
  value       = aws_security_group.db.id
}

output "edge_network_acl_id" {
  description = "Network ACL of the public subnets. Rule numbers below 100 are reserved for the automatic block."
  value       = aws_network_acl.edge.id
}

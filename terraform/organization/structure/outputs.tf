output "root_id" {
  description = "ID of the organization root (read through the data source; not managed here)"
  value       = local.root_id
}

output "organizational_unit_ids" {
  description = "IDs of the D-023 OUs, by name"
  value = {
    Security      = aws_organizations_organizational_unit.security.id
    Sandbox       = aws_organizations_organizational_unit.sandbox.id
    Workloads     = aws_organizations_organizational_unit.workloads.id
    NonProduction = aws_organizations_organizational_unit.nonproduction.id
    Production    = aws_organizations_organizational_unit.production.id
  }
}

output "account_parents" {
  description = "Parent (OU ID) of each managed member account"
  value = {
    security = aws_organizations_account.security.parent_id
    lab      = aws_organizations_account.lab.parent_id
  }
}

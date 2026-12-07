output "state_bucket_name" {
  description = "Name of this account's Terraform state bucket (cloudguard-tfstate-<account-id>)"
  value       = aws_s3_bucket.state.id
}

output "state_bucket_arn" {
  description = "ARN of this account's Terraform state bucket"
  value       = aws_s3_bucket.state.arn
}

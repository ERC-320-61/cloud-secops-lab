output "log_bucket_name" {
  description = "Organization trail log bucket (cloudguard-org-trail-<security-account-id>). Input to terraform/org-trail/trail/ as TF_VAR_log_bucket_name."
  value       = aws_s3_bucket.logs.id
}

output "log_bucket_arn" {
  description = "ARN of the organization trail log bucket"
  value       = aws_s3_bucket.logs.arn
}

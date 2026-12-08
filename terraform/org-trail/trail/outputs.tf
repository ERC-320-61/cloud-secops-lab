output "trail_arn" {
  description = "ARN of the organization trail"
  value       = aws_cloudtrail.org.arn
}

output "trail_home_region" {
  description = "Home Region of the organization trail"
  value       = aws_cloudtrail.org.home_region
}

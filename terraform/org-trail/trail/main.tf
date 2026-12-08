############################################################
# Organization trail (D-025)
#
# One multi-Region organization trail owned by Management. It records
# management events (read and write) for every account in the organization and
# delivers them to the Security log bucket, under AWSLogs/<organization-id>/.
#
# Deliberately minimal (D-025):
#   - no KMS key (the bucket uses SSE-S3; KMS is a Phase 2B decision)
#   - no CloudWatch Logs delivery, no SNS topic, no CloudTrail Insights
#   - no data events: the advanced event selector below selects Management only
#
# Prerequisite: CloudTrail trusted access in AWS Organizations
# (organizations enable-aws-service-access --service-principal
# cloudtrail.amazonaws.com). CloudTrail creates its service-linked role
# AWSServiceRoleForCloudTrail when this trail is created.
############################################################

resource "aws_cloudtrail" "org" {
  name           = var.trail_name
  s3_bucket_name = var.log_bucket_name

  is_organization_trail         = true
  is_multi_region_trail         = true
  include_global_service_events = true
  enable_log_file_validation    = true

  advanced_event_selector {
    name = "Management events (read and write) only"

    field_selector {
      field  = "eventCategory"
      equals = ["Management"]
    }
  }
}

# TFLint configuration shared by every Terraform root (Phase 2A.3 baseline CI).
# CI runs `tflint --init` once, then lints each root with --chdir and this file.

plugin "terraform" {
  enabled = true
  preset  = "recommended"
}

plugin "aws" {
  enabled = true
  version = "0.50.0"
  source  = "github.com/terraform-linters/tflint-ruleset-aws"
}

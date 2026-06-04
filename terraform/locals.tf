# -----------------------------------------------------------------------------
# Locals – derived values used across modules
# -----------------------------------------------------------------------------

data "aws_caller_identity" "current" {}

locals {
  account_id = var.aws_account_id != "" ? var.aws_account_id : data.aws_caller_identity.current.account_id

  # Common tags applied to every resource
  common_tags = {
    Project     = var.project_name
    Environment = var.environment
    ManagedBy   = "terraform"
  }

  # Fully-qualified ESO service account reference
  eso_sa = "${var.eso_namespace}:${var.eso_service_account_name}"
}

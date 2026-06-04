# -----------------------------------------------------------------------------
# IAM Role & Policy for External Secrets Operator (IRSA)
#
# ESO runs as a pod in EKS and needs AWS permissions to read secrets from
# AWS Secrets Manager. We use IRSA (IAM Roles for Service Accounts) so the
# ESO pod receives temporary AWS credentials via OIDC – no long-lived keys.
# -----------------------------------------------------------------------------

# ── 1. IAM Policy Document – least-privilege access to Secrets Manager ───

data "aws_iam_policy_document" "eso_secrets_manager" {
  # Allow listing / batch-get across all secrets (needed for discovery)
  statement {
    sid    = "ListSecrets"
    effect = "Allow"
    actions = [
      "secretsmanager:ListSecrets",
      "secretsmanager:BatchGetSecretValue",
    ]
    resources = ["*"]
  }

  # Allow reading specific secrets under our project prefix
  statement {
    sid    = "ReadSecrets"
    effect = "Allow"
    actions = [
      "secretsmanager:GetSecretValue",
      "secretsmanager:DescribeSecret",
      "secretsmanager:GetResourcePolicy",
      "secretsmanager:ListSecretVersionIds",
    ]
    resources = [
      "arn:aws:secretsmanager:${var.aws_region}:${local.account_id}:secret:${var.secrets_prefix}/*",
    ]
  }
}

# ── 2. IAM Policy resource ──────────────────────────────────────────────

resource "aws_iam_policy" "eso_secrets_manager" {
  name        = "${var.project_name}-eso-secrets-policy"
  description = "Allows External Secrets Operator to read secrets from AWS Secrets Manager"
  policy      = data.aws_iam_policy_document.eso_secrets_manager.json

  tags = local.common_tags
}

# ── 3. IAM Role for ESO with OIDC trust (IRSA) ─────────────────────────
#
# We use the terraform-aws-modules/iam submodule that purpose-builds
# IAM roles for EKS service accounts, including the OIDC trust policy.

module "eso_irsa" {
  source  = "terraform-aws-modules/iam/aws//modules/iam-role-for-service-accounts-eks"
  version = "~> 5.50"

  role_name = "${var.project_name}-eso-role"

  # Attach our custom policy
  attach_custom_iam_policy = true
  custom_iam_policy_arns   = {
    policy = aws_iam_policy.eso_secrets_manager.arn
  }

  # OIDC trust – scope to the ESO ServiceAccount in its namespace
  oidc_providers = {
    main = {
      provider_arn               = module.eks.oidc_provider_arn
      namespace_service_accounts = [local.eso_sa]
    }
  }

  tags = local.common_tags
}

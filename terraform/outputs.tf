# -----------------------------------------------------------------------------
# Outputs – values needed by the Kubernetes/Helm layer
# -----------------------------------------------------------------------------

# ── VPC ──────────────────────────────────────────────────────────────────

output "vpc_id" {
  description = "VPC ID"
  value       = module.vpc.vpc_id
}

output "private_subnet_ids" {
  description = "Private subnet IDs (used by EKS node groups)"
  value       = module.vpc.private_subnets
}

output "public_subnet_ids" {
  description = "Public subnet IDs (used by load balancers)"
  value       = module.vpc.public_subnets
}

# ── EKS Cluster ──────────────────────────────────────────────────────────

output "cluster_name" {
  description = "EKS cluster name (use with `aws eks update-kubeconfig`)"
  value       = module.eks.cluster_name
}

output "cluster_endpoint" {
  description = "EKS cluster API server endpoint"
  value       = module.eks.cluster_endpoint
}

output "cluster_oidc_issuer_url" {
  description = "OIDC issuer URL for the EKS cluster (used in IRSA trust policies)"
  value       = module.eks.cluster_oidc_issuer_url
}

output "oidc_provider_arn" {
  description = "IAM OIDC provider ARN (used in IRSA trust policies)"
  value       = module.eks.oidc_provider_arn
}

# ── ESO IAM Role ────────────────────────────────────────────────────────

output "eso_iam_role_arn" {
  description = "IAM Role ARN for the External Secrets Operator (annotate on K8s ServiceAccount)"
  value       = module.eso_irsa.iam_role_arn
}

output "eso_iam_role_name" {
  description = "IAM Role name for ESO"
  value       = module.eso_irsa.iam_role_name
}

# ── Secrets Manager ──────────────────────────────────────────────────────

output "secrets_arns" {
  description = "ARNs of all created AWS Secrets Manager secrets"
  value = {
    app_config      = aws_secretsmanager_secret.app_config.arn
    db_credentials  = aws_secretsmanager_secret.db_credentials.arn
    api_token       = aws_secretsmanager_secret.api_token.arn
    tls_cert        = aws_secretsmanager_secret.tls_cert.arn
  }
}

# ── Quick-start commands ─────────────────────────────────────────────────

output "kubeconfig_command" {
  description = "Command to update kubeconfig for the new cluster"
  value       = "aws eks update-kubeconfig --region ${var.aws_region} --name ${module.eks.cluster_name}"
}

output "eso_helm_install_command" {
  description = "Helm command to install ESO with the correct IRSA annotation"
  value = <<-EOT
    helm repo add external-secrets https://charts.external-secrets.io && \
    helm repo update && \
    helm upgrade --install external-secrets external-secrets/external-secrets \
      --namespace ${var.eso_namespace} \
      --create-namespace \
      --set serviceAccount.annotations."eks\.amazonaws\.com/role-arn"="${module.eso_irsa.iam_role_arn}" \
      --version ${var.eso_helm_chart_version}
  EOT
}

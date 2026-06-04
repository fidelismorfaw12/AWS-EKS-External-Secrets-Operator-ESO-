#!/usr/bin/env bash
# -----------------------------------------------------------------------------
# install-eso.sh – Deploy ESO and apply all manifest files
#
# Prerequisites:
#   - kubectl configured with EKS cluster access
#   - helm 3 installed
#   - ESO IAM Role ARN (from Terraform output: eso_iam_role_arn)
#
# Usage:
#   ./install-eso.sh <ESO_IAM_ROLE_ARN> <AWS_REGION>
#   ./install-eso.sh arn:aws:iam::123456789012:role/eks-eso-demo-eso-role us-east-1
# -----------------------------------------------------------------------------

set -euo pipefail

ESO_ROLE_ARN="${1:?Usage: $0 <ESO_IAM_ROLE_ARN> <AWS_REGION>}"
AWS_REGION="${2:-us-east-1}"

echo "============================================="
echo " External Secrets Operator – EKS Deployment"
echo "============================================="
echo ""
echo "IAM Role ARN : ${ESO_ROLE_ARN}"
echo "AWS Region   : ${AWS_REGION}"
echo ""

# ── Step 1: Add ESO Helm Repository ──────────────────────────────────────
echo ">>> Adding External Secrets Operator Helm repository..."
helm repo add external-secrets https://charts.external-secrets.io
helm repo update

# ── Step 2: Install ESO via Helm ─────────────────────────────────────────
echo ">>> Installing External Secrets Operator via Helm..."
helm upgrade --install external-secrets \
  external-secrets/external-secrets \
  --namespace external-secrets \
  --create-namespace \
  --set serviceAccount.annotations."eks\.amazonaws\.com/role-arn"="${ESO_ROLE_ARN}" \
  --version 0.13.0 \
  --wait \
  --timeout 5m

echo ">>> ESO installation complete."
echo ""

# ── Step 3: Verify ESO pods are running ──────────────────────────────────
echo ">>> Checking ESO pod status..."
kubectl get pods -n external-secrets
echo ""

# ── Step 4: Apply ClusterSecretStore ─────────────────────────────────────
echo ">>> Applying ClusterSecretStore..."
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Replace placeholders in the ClusterSecretStore manifest
ESO_STORE_FILE="${SCRIPT_DIR}/eso-stores/clustersecretstore.yaml"
if [ -f "${ESO_STORE_FILE}" ]; then
  sed -e "s|role: \"\"|role: \"${ESO_ROLE_ARN}\"|g" \
      -e "s|region: us-east-1|region: ${AWS_REGION}|g" \
      "${ESO_STORE_FILE}" | kubectl apply -f -
  echo ">>> ClusterSecretStore applied."
else
  echo "WARNING: ${ESO_STORE_FILE} not found. Apply manually."
fi
echo ""

# ── Step 5: Apply ExternalSecret manifests ────────────────────────────────
echo ">>> Applying ExternalSecret manifests..."
ESO_SECRETS_DIR="${SCRIPT_DIR}/eso-externalsecrets"
if [ -d "${ESO_SECRETS_DIR}" ]; then
  kubectl apply -k "${ESO_SECRETS_DIR}"
  echo ">>> ExternalSecret manifests applied."
else
  echo "WARNING: ${ESO_SECRETS_DIR} not found. Apply manually."
fi
echo ""

# ── Step 6: Wait for ExternalSecret sync ─────────────────────────────────
echo ">>> Waiting 10 seconds for ExternalSecrets to sync..."
sleep 10

echo ">>> Checking ExternalSecret status..."
kubectl get externalsecrets -A
echo ""

# ── Step 7: Show synced Kubernetes Secrets ────────────────────────────────
echo ">>> Checking synced Kubernetes Secrets..."
kubectl get secrets -n default
kubectl get secrets -n demo-app 2>/dev/null || true
echo ""

echo "============================================="
echo " ESO Deployment Complete!"
echo "============================================="
echo ""
echo "Next steps:"
echo "  1. Verify secret contents:  kubectl get secret app-config -o yaml"
echo "  2. Deploy the demo app:     helm install demo-app ./demo-app"
echo "  3. Check ESO logs:          kubectl logs -n external-secrets -l app.kubernetes.io/name=external-secrets"

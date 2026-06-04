# AWS EKS + External Secrets Operator (ESO) – End-to-End Project

> **Production-grade** infrastructure for syncing AWS Secrets Manager secrets into Kubernetes using the External Secrets Operator, deployed on AWS EKS with Terraform and Helm.

---

## Table of Contents

- [Architecture Overview](#architecture-overview)
- [How ESO Works](#how-eso-works)
- [Prerequisites](#prerequisites)
- [Project Structure](#project-structure)
- [Quick Start](#quick-start)
- [Phase 1 – Terraform Infrastructure](#phase-1--terraform-infrastructure)
  - [What Gets Created](#what-gets-created)
  - [Deploying Terraform](#deploying-terraform)
  - [Terraform Outputs](#terraform-outputs)
- [Phase 2 – Kubernetes & Helm (ESO)](#phase-2--kubernetes--helm-eso)
  - [Step-by-Step Deployment](#step-by-step-deployment)
  - [Understanding Each Component](#understanding-each-component)
- [ESO Deep Dive – ExternalSecret Patterns](#eso-deep-dive--externalsecret-patterns)
  - [Pattern 1: Explicit Key Mapping (data)](#pattern-1-explicit-key-mapping-data)
  - [Pattern 2: Extract All Keys (dataFrom)](#pattern-2-extract-all-keys-datafrom)
  - [Pattern 3: Plain-Text Secret](#pattern-3-plain-text-secret)
  - [Pattern 4: TLS Certificate with Templating](#pattern-4-tls-certificate-with-templating)
  - [Pattern 5: Cross-Namespace with ClusterSecretStore](#pattern-5-cross-namespace-with-clustersecretstore)
- [IRSA – How Pod Identity Works](#irsa--how-pod-identity-works)
- [Verification & Testing](#verification--testing)
- [Cleanup / Teardown](#cleanup--teardown)
- [Troubleshooting](#troubleshooting)
- [Cost Estimate](#cost-estimate)
- [Security Considerations](#security-considerations)

---

## Architecture Overview

```
┌─────────────────────────────────────────────────────────────────────────────┐
│                              AWS Cloud                                      │
│                                                                             │
│  ┌───────────────────────────────────────────────────────────────────┐      │
│  │  VPC (terraform-aws-modules/vpc/aws)                             │      │
│  │                                                                   │      │
│  │  ┌─────────────┐  ┌─────────────┐  ┌─────────────┐              │      │
│  │  │  AZ: us-     │  │  AZ: us-     │  │  AZ: us-     │              │      │
│  │  │  east-1a    │  │  east-1b    │  │  east-1c    │              │      │
│  │  │             │  │             │  │             │              │      │
│  │  │ ┌────────┐  │  │ ┌────────┐  │  │ ┌────────┐  │              │      │
│  │  │ │Private │  │  │ │Private │  │  │ │Private │  │              │      │
│  │  │ │Subnet  │  │  │ │Subnet  │  │  │ │Subnet  │  │              │      │
│  │  │ │(EKS    │  │  │ │(EKS    │  │  │ │(EKS    │  │              │      │
│  │  │ │ Nodes) │  │  │ │ Nodes) │  │  │ │ Nodes) │  │              │      │
│  │  │ └────────┘  │  │ └────────┘  │  │ └────────┘  │              │      │
│  │  │ ┌────────┐  │  │ ┌────────┐  │  │ ┌────────┐  │              │      │
│  │  │ │Public  │  │  │ │Public  │  │  │ │Public  │  │              │      │
│  │  │ │Subnet  │  │  │ │Subnet  │  │  │ │Subnet  │  │              │      │
│  │  │ │(NAT/LB)│  │  │ │(NAT/LB)│  │  │ │(NAT/LB)│  │              │      │
│  │  │ └────────┘  │  │ └────────┘  │  │ └────────┘  │              │      │
│  │  └─────────────┘  └─────────────┘  └─────────────┘              │      │
│  └───────────────────────────────────────────────────────────────────┘      │
│                                                                             │
│  ┌───────────────────────────────────────────────────────────────────┐      │
│  │  EKS Cluster (terraform-aws-modules/eks/aws)                     │      │
│  │                                                                   │      │
│  │  ┌──────────────────────────────────────────────────────────┐    │      │
│  │  │  external-secrets namespace                              │    │      │
│  │  │                                                          │    │      │
│  │  │  ESO Pod ──IRSA──▶ IAM Role ──▶ AWS Secrets Manager     │    │      │
│  │  │    │                           (read secrets)            │    │      │
│  │  │    │                                                     │    │      │
│  │  │    ▼                                                     │    │      │
│  │  │  ClusterSecretStore ←── reference ──┐                   │    │      │
│  │  └──────────────────────────────────────│──────────────────┘    │      │
│  │                                         │                        │      │
│  │  ┌──────────────────────────────────────│──────────────────┐    │      │
│  │  │  default / demo-app namespace        │                  │    │      │
│  │  │                                      ▼                  │    │      │
│  │  │  ExternalSecret ──sync──▶ K8s Secret ──mount──▶ App Pod│    │      │
│  │  └──────────────────────────────────────────────────────────┘    │      │
│  └───────────────────────────────────────────────────────────────────┘      │
│                                                                             │
│  ┌───────────────────────────────────────────────────────────────────┐      │
│  │  AWS Secrets Manager                                             │      │
│  │    ├── eks-eso-demo/app-config      (JSON: DB_URL, API_KEY...)  │      │
│  │    ├── eks-eso-demo/db-credentials  (JSON: username, password)  │      │
│  │    ├── eks-eso-demo/api-token       (plain text)                │      │
│  │    └── eks-eso-demo/tls-cert        (JSON: tls_crt, tls_key)    │      │
│  └───────────────────────────────────────────────────────────────────┘      │
└─────────────────────────────────────────────────────────────────────────────┘
```

---

## How ESO Works

The External Secrets Operator bridges AWS Secrets Manager and Kubernetes Secrets through a declarative, GitOps-friendly workflow:

1. **AWS Secrets Manager** stores your sensitive data (DB passwords, API keys, TLS certs) with full audit logging, rotation, and encryption at rest.

2. **ESO Controller** runs as a pod in your EKS cluster. It watches for `ExternalSecret` custom resources and periodically syncs them with AWS.

3. **ClusterSecretStore** tells ESO *where* to find secrets (AWS Secrets Manager in a specific region) and *how* to authenticate (IRSA via OIDC). It is cluster-scoped so any namespace can reference it.

4. **ExternalSecret** defines *what* to sync — which AWS secret name, which JSON property, and which Kubernetes Secret to create or update. ESO creates a standard Kubernetes `Secret` that any pod can consume via `env` or `volume` mounts.

5. **IRSA (IAM Roles for Service Accounts)** provides temporary AWS credentials to the ESO pod without long-lived access keys. The EKS OIDC provider issues a JWT token that the ESO pod's ServiceAccount exchanges for AWS STS credentials scoped to the ESO IAM role.

The key benefit: **you never store AWS credentials in Kubernetes**. The entire chain uses ephemeral, automatically-rotated credentials via OIDC federation.

---

## Prerequisites

| Tool | Version | Purpose |
|------|---------|---------|
| [Terraform](https://developer.hashicorp.com/terraform/downloads) | >= 1.5.7 | Infrastructure provisioning |
| [AWS CLI](https://docs.aws.amazon.com/cli/latest/userguide/install-cliv2.html) | >= 2.0 | AWS authentication & EKS kubeconfig |
| [kubectl](https://kubernetes.io/docs/tasks/tools/) | >= 1.28 | Kubernetes cluster management |
| [Helm](https://helm.sh/docs/intro/install/) | >= 3.12 | ESO & app deployment |
| AWS Account with admin access | — | Creating VPC, EKS, IAM, Secrets Manager |

Configure AWS credentials:
```bash
export AWS_ACCESS_KEY_ID="your-access-key"
export AWS_SECRET_ACCESS_KEY="your-secret-key"
export AWS_DEFAULT_REGION="us-east-1"
```

---

## Project Structure

```
aws-eks-eso-project/
├── terraform/                           # Infrastructure as Code
│   ├── versions.tf                      # Terraform & provider version constraints
│   ├── variables.tf                     # All configurable variables with defaults
│   ├── locals.tf                        # Derived values (account ID, tags, SA ref)
│   ├── vpc.tf                           # VPC module (terraform-aws-modules/vpc/aws)
│   ├── eks.tf                           # EKS module (terraform-aws-modules/eks/aws)
│   ├── eso-iam.tf                       # IAM role + policy for ESO (IRSA)
│   ├── secrets.tf                       # AWS Secrets Manager demo secrets
│   └── outputs.tf                       # Cluster details, role ARN, helper commands
│
├── kubernetes-helm/                     # Kubernetes manifests & Helm charts
│   ├── install-eso.sh                   # Automated ESO deployment script
│   ├── eso-operator/                    # ESO Helm chart (umbrella wrapper)
│   │   ├── Chart.yaml
│   │   ├── values.yaml
│   │   └── templates/
│   │       ├── _helpers.tpl
│   │       ├── namespace.yaml
│   │       └── serviceaccount.yaml
│   ├── eso-stores/                      # ClusterSecretStore & SecretStore manifests
│   │   ├── clustersecretstore.yaml
│   │   ├── secretstore.yaml
│   │   └── kustomization.yaml
│   ├── eso-externalsecrets/             # ExternalSecret manifests (5 patterns)
│   │   ├── 01-app-config-externalsecret.yaml
│   │   ├── 02-db-credentials-externalsecret.yaml
│   │   ├── 03-api-token-externalsecret.yaml
│   │   ├── 04-tls-cert-externalsecret.yaml
│   │   ├── 05-multi-namespace-externalsecret.yaml
│   │   └── kustomization.yaml
│   └── demo-app/                        # Demo app Helm chart (consumes ESO secrets)
│       ├── Chart.yaml
│       ├── values.yaml
│       └── templates/
│           ├── _helpers.tpl
│           ├── namespace.yaml
│           ├── externalsecret.yaml
│           ├── deployment.yaml
│           └── service.yaml
│
└── README.md                            # This file
```

---

## Quick Start

```bash
# 1. Clone / navigate to the project
cd aws-eks-eso-project/

# 2. Deploy infrastructure
cd terraform/
terraform init
terraform plan
terraform apply

# 3. Configure kubectl
aws eks update-kubeconfig --region us-east-1 --name eks-eso-demo

# 4. Get the ESO IAM Role ARN
export ESO_ROLE_ARN=$(terraform output -raw eso_iam_role_arn)

# 5. Deploy ESO and all manifests
cd ../kubernetes-helm/
./install-eso.sh "$ESO_ROLE_ARN" us-east-1

# 6. Deploy the demo app
helm install demo-app ./demo-app --namespace demo-app

# 7. Verify secrets are synced
kubectl get externalsecrets -A
kubectl get secrets -A | grep -E "app-config|db-credentials|api-token|tls-cert"
```

---

## Phase 1 – Terraform Infrastructure

### What Gets Created

| Resource | Module/Resource | Description |
|----------|----------------|-------------|
| **VPC** | `terraform-aws-modules/vpc/aws ~> 6.0` | 3-AZ VPC with public & private subnets, NAT Gateway, DNS support |
| **EKS Cluster** | `terraform-aws-modules/eks/aws ~> 21.0` | Kubernetes 1.31 cluster with managed node group, OIDC provider for IRSA |
| **ESO IAM Role** | `terraform-aws-modules/iam/aws ~> 5.50` | IAM role with OIDC trust policy + Secrets Manager read permissions |
| **ESO IAM Policy** | Custom `aws_iam_policy` | Least-privilege policy scoped to `eks-eso-demo/*` secrets |
| **AWS Secrets** | `aws_secretsmanager_secret` | 4 demo secrets (app config, DB creds, API token, TLS cert) |

### Deploying Terraform

```bash
cd terraform/

# Initialize providers and modules
terraform init

# Review the plan (recommended)
terraform plan -out=tfplan

# Apply the infrastructure
terraform apply tfplan
```

**Customizing for your environment:**

```bash
# Override defaults via CLI flags
terraform apply \
  -var="aws_region=eu-west-1" \
  -var="cluster_name=my-prod-cluster" \
  -var="environment=production" \
  -var="single_nat_gateway=false" \
  -var="node_group_desired_size=3" \
  -var="cluster_endpoint_public_access=false"
```

### Terraform Outputs

After `terraform apply`, key outputs are available:

```bash
# EKS cluster name
terraform output cluster_name

# IAM Role ARN for ESO (needed by Helm install)
terraform output eso_iam_role_arn

# Quick kubeconfig command
terraform output kubeconfig_command

# Full Helm install command with the correct role ARN
terraform output eso_helm_install_command
```

---

## Phase 2 – Kubernetes & Helm (ESO)

### Step-by-Step Deployment

#### Step 1: Configure kubectl

```bash
aws eks update-kubeconfig \
  --region us-east-1 \
  --name eks-eso-demo
```

#### Step 2: Install ESO via Helm

```bash
# Get the ESO IAM Role ARN from Terraform
export ESO_ROLE_ARN=$(terraform -chdir=terraform output -raw eso_iam_role_arn)

# Add the ESO Helm repository
helm repo add external-secrets https://charts.external-secrets.io
helm repo update

# Install ESO with IRSA annotation
helm upgrade --install external-secrets \
  external-secrets/external-secrets \
  --namespace external-secrets \
  --create-namespace \
  --set serviceAccount.annotations."eks\.amazonaws\.com/role-arn"="${ESO_ROLE_ARN}" \
  --version 0.13.0 \
  --wait
```

The critical line is `--set serviceAccount.annotations."eks\.amazonaws\.com/role-arn"`. This annotates the ESO ServiceAccount with the IAM role ARN, enabling IRSA. When the ESO pod starts, the EKS OIDC provider injects temporary AWS credentials into the pod environment.

#### Step 3: Apply ClusterSecretStore

```bash
# Replace the role ARN placeholder and apply
sed "s|role: \"\"|role: \"${ESO_ROLE_ARN}\"|g" \
  kubernetes-helm/eso-stores/clustersecretstore.yaml | \
  kubectl apply -f -
```

#### Step 4: Apply ExternalSecret Manifests

```bash
kubectl apply -k kubernetes-helm/eso-externalsecrets/
```

#### Step 5: Deploy the Demo App

```bash
helm install demo-app \
  kubernetes-helm/demo-app/ \
  --namespace demo-app \
  --set eso.eso.awsSecretName=eks-eso-demo/app-config
```

### Understanding Each Component

**ClusterSecretStore** is the bridge between Kubernetes and AWS. It defines:
- **Provider**: `aws` with `service: SecretsManager`
- **Region**: Which AWS region to query
- **Role**: The IAM Role ARN to assume
- **Auth**: JWT authentication referencing the ESO ServiceAccount

**ExternalSecret** is the sync definition. It specifies:
- **secretStoreRef**: Which store to use (ClusterSecretStore or SecretStore)
- **target**: The Kubernetes Secret to create (name, type, labels)
- **data / dataFrom**: What to sync from AWS and how to map keys
- **refreshInterval**: How often ESO re-checks AWS for changes

---

## ESO Deep Dive – ExternalSecret Patterns

### Pattern 1: Explicit Key Mapping (`data`)

**File**: `01-app-config-externalsecret.yaml`

When you need precise control over which AWS secret keys map to which K8s secret keys, use the `data` field. Each entry specifies a `secretKey` (the K8s key name) and a `remoteRef` pointing to the AWS secret name and JSON property.

```yaml
data:
  - secretKey: DATABASE_URL
    remoteRef:
      key: eks-eso-demo/app-config
      property: DATABASE_URL
  - secretKey: API_KEY
    remoteRef:
      key: eks-eso-demo/app-config
      property: API_KEY
```

This pattern is ideal when:
- Key names differ between AWS and Kubernetes
- You only want a subset of the AWS secret's keys
- You want to rename keys for application compatibility

### Pattern 2: Extract All Keys (`dataFrom`)

**File**: `02-db-credentials-externalsecret.yaml`

When the AWS secret contains multiple key-value pairs and you want all of them synced without listing each one, use `dataFrom.extract`. ESO reads every key from the AWS secret and creates matching keys in the Kubernetes Secret.

```yaml
dataFrom:
  - extract:
      key: eks-eso-demo/db-credentials
```

This pattern also supports **templating** to create derived values. In this example, individual DB fields are combined into a connection string:

```yaml
target:
  template:
    data:
      connection_string: "postgresql://{{ .username }}:{{ .password }}@{{ .host }}:{{ .port }}/{{ .dbname }}"
```

### Pattern 3: Plain-Text Secret

**File**: `03-api-token-externalsecret.yaml`

When the AWS secret value is a plain string (not JSON), simply omit the `property` field. ESO will use the entire secret value as-is.

```yaml
data:
  - secretKey: token
    remoteRef:
      key: eks-eso-demo/api-token
      # No "property" → entire value is used
```

### Pattern 4: TLS Certificate with Templating

**File**: `04-tls-cert-externalsecret.yaml`

Kubernetes TLS Secrets require specific key names (`tls.crt` and `tls.key`) and the `kubernetes.io/tls` type. ESO's `template` field lets you transform AWS secret keys to match these requirements.

```yaml
target:
  template:
    type: kubernetes.io/tls
    data:
      tls.crt: "{{ .tls_crt }}"
      tls.key: "{{ .tls_key }}"
```

### Pattern 5: Cross-Namespace with ClusterSecretStore

**File**: `05-multi-namespace-externalsecret.yaml`

A `ClusterSecretStore` can be referenced from any namespace. This example creates an ExternalSecret in the `demo-app` namespace that references the cluster-scoped store, demonstrating that ESO works seamlessly across namespace boundaries without duplicating store configurations.

---

## IRSA – How Pod Identity Works

IRSA (IAM Roles for Service Accounts) is the mechanism that gives ESO pods temporary AWS credentials without storing access keys. Here is the flow:

```
1. EKS OIDC Provider issues a JWT token to the pod
   └── The JWT contains the ServiceAccount identity:
       sub: "system:serviceaccount:external-secrets:external-secrets"
       aud: "sts.amazonaws.com"

2. ESO pod exchanges the JWT for temporary AWS credentials
   └── sts:AssumeRoleWithWebIdentity called with:
       RoleArn: arn:aws:iam::123456789012:role/eks-eso-demo-eso-role
       WebIdentityToken: <JWT>

3. AWS STS validates the JWT against the OIDC provider
   └── Checks the OIDC trust policy conditions:
       StringEquals on sub  → "system:serviceaccount:external-secrets:external-secrets"
       StringEquals on aud  → "sts.amazonaws.com"

4. STS returns temporary credentials (access key + secret key + session token)
   └── These are injected as environment variables into the ESO pod

5. ESO uses these credentials to call AWS Secrets Manager
   └── secretsmanager:GetSecretValue, secretsmanager:DescribeSecret, etc.
```

The IAM trust policy (created by Terraform) ensures only the ESO ServiceAccount in the `external-secrets` namespace can assume the role. This provides **pod-level** IAM isolation — different workloads can have different AWS permissions.

---

## Verification & Testing

After deploying everything, run these commands to verify the end-to-end flow:

```bash
# 1. Check ESO pods are running
kubectl get pods -n external-secrets

# 2. Check ClusterSecretStore is ready
kubectl get clustersecretstore aws-secretsmanager -o wide

# 3. Check all ExternalSecrets are synced
kubectl get externalsecrets -A

# Expected output:
# NAMESPACE    NAME                    STORE                 REFRESH INTERVAL   STATUS   READY
# default      app-config              aws-secretsmanager    1h                 Synced   True
# default      db-credentials          aws-secretsmanager    15m                Synced   True
# default      api-token               aws-secretsmanager    1h                 Synced   True
# default      tls-cert                aws-secretsmanager    24h                Synced   True
# demo-app     demo-app-secrets        aws-secretsmanager    5m                 Synced   True

# 4. Verify the K8s Secrets exist
kubectl get secrets -n default
kubectl get secrets -n demo-app

# 5. Inspect a synced secret (base64-decoded)
kubectl get secret app-config -o jsonpath='{.data.DATABASE_URL}' | base64 -d
kubectl get secret db-credentials -o jsonpath='{.data.connection_string}' | base64 -d
kubectl get secret tls-cert -o jsonpath='{.type}' 

# 6. Check the demo app is running and has the secrets
kubectl get pods -n demo-app
kubectl exec -n demo-app deploy/demo-app -- env | grep -E "DATABASE_URL|API_KEY"

# 7. Test secret rotation — update a secret in AWS
aws secretsmanager put-secret-value \
  --secret-id eks-eso-demo/app-config \
  --secret-string '{"DATABASE_URL":"postgresql://newuser:newpass@newhost:5432/newdb","API_KEY":"rotated-key","JWT_SECRET":"rotated-jwt","REDIS_URL":"redis://new-redis:6379/0"}'

# Wait for ESO to re-sync (check refreshInterval)
kubectl get externalsecret app-config -o jsonpath='{.status.conditions[0].status}'

# 8. Watch ESO logs for sync activity
kubectl logs -n external-secrets -l app.kubernetes.io/name=external-secrets --tail=50 -f
```

---

## Cleanup / Teardown

Destroy resources in reverse order to avoid dependency errors:

```bash
# 1. Uninstall the demo app
helm uninstall demo-app --namespace demo-app

# 2. Remove ExternalSecrets and ClusterSecretStore
kubectl delete -k kubernetes-helm/eso-externalsecrets/
kubectl delete -f kubernetes-helm/eso-stores/clustersecretstore.yaml
kubectl delete -f kubernetes-helm/eso-stores/secretstore.yaml

# 3. Uninstall ESO via Helm
helm uninstall external-secrets --namespace external-secrets
kubectl delete namespace external-secrets demo-app

# 4. Destroy all Terraform infrastructure
cd terraform/
terraform destroy

# Type 'yes' when prompted. This will remove:
#   - AWS Secrets Manager secrets
#   - ESO IAM Role and Policy
#   - EKS Cluster and Node Groups
#   - VPC, Subnets, NAT Gateways, Internet Gateway
```

---

## Troubleshooting

### ESO pods not starting

```bash
# Check pod events
kubectl describe pod -n external-secrets -l app.kubernetes.io/name=external-secrets

# Common issue: IRSA annotation not set correctly
kubectl get sa external-secrets -n external-secrets -o yaml | grep annotations -A5
```

### ExternalSecret stuck in `SecretSyncedError`

```bash
# Check the ExternalSecret status
kubectl describe externalsecret <name> -n <namespace>

# Common causes:
# 1. IAM role doesn't have permission for the secret
# 2. Secret name doesn't exist in AWS Secrets Manager
# 3. OIDC trust policy doesn't match the ServiceAccount
```

### ClusterSecretStore not ready

```bash
# Check store validation status
kubectl describe clustersecretstore aws-secretsmanager

# Ensure:
# 1. The role ARN is set correctly
# 2. The ServiceAccount reference includes namespace (required for ClusterSecretStore)
# 3. ESO pods are running and healthy
```

### IRSA credentials not working

```bash
# Check if the OIDC provider exists in IAM
aws iam list-open-id-connect-providers --query "OpenIDConnectProviderList[].Arn"

# Verify the trust policy on the ESO IAM role
aws iam get-role --role-name eks-eso-demo-eso-role --query 'Role.AssumeRolePolicyDocument'

# Check the ServiceAccount annotation
kubectl get sa external-secrets -n external-secrets -o jsonpath='{.metadata.annotations}'
```

### Secrets not appearing in Kubernetes

```bash
# Check if ExternalSecret found the AWS secret
kubectl get externalsecret <name> -o yaml

# Check ESO controller logs
kubectl logs -n external-secrets deploy/external-secrets --tail=100

# Verify AWS secret exists
aws secretsmanager describe-secret --secret-id eks-eso-demo/app-config
```

---

## Cost Estimate

Approximate monthly cost for the default configuration (us-east-1, single NAT):

| Resource | Specification | Monthly Cost |
|----------|--------------|--------------|
| EKS Control Plane | 1 cluster | $73.00 |
| EC2 Worker Nodes | 2x m6i.large (on-demand) | $140.00 |
| NAT Gateway | 1x (single_nat_gateway=true) | $32.00 |
| EBS Volumes | 2x 80 GB gp3 | $12.00 |
| Secrets Manager | 4 secrets | $1.60 |
| Data Transfer | Estimated | ~$5.00 |
| **Total** | | **~$263.60/mo** |

To reduce costs for development:
- Set `single_nat_gateway = true` (saves ~$64/mo vs. 3 NAT Gateways)
- Use `capacity_type = "SPOT"` for node groups (saves ~60-70%)
- Use smaller instance types like `t3.medium` (saves ~50%)
- Reduce `desired_size` to 1 node

---

## Security Considerations

1. **Least-Privilege IAM**: The ESO IAM policy is scoped to `eks-eso-demo/*` secrets only. The `ListSecrets` and `BatchGetSecretValue` actions are on `*` because AWS requires it for discovery, but `GetSecretValue` is restricted to specific ARN patterns.

2. **No Long-Lived Credentials**: IRSA uses ephemeral STS tokens (valid for 1 hour, auto-rotated). No AWS access keys are stored in Kubernetes Secrets, ConfigMaps, or environment variables.

3. **OIDC Trust Scoping**: The IAM role trust policy is scoped to the exact ServiceAccount (`external-secrets:external-secrets`). No other pod in the cluster can assume this role.

4. **Network Isolation**: Worker nodes run in private subnets with no direct internet access. Egress goes through NAT Gateways. Set `endpoint_public_access = false` for production.

5. **Secret Encryption**: AWS Secrets Manager encrypts secrets at rest using KMS. EKS can also enable envelope encryption for Kubernetes Secrets with a KMS key.

6. **Audit Trail**: AWS CloudTrail logs all Secrets Manager API calls. EKS audit logs (enabled by default in our config) track who accessed which secrets.

7. **Rotation**: For production, enable AWS Secrets Manager automatic rotation with Lambda rotation functions. ESO will pick up the new secret value on the next `refreshInterval` cycle.

---

## Module References

| Module | Version | Source |
|--------|---------|--------|
| terraform-aws-modules/vpc/aws | ~> 6.0 | https://registry.terraform.io/modules/terraform-aws-modules/vpc/aws |
| terraform-aws-modules/eks/aws | ~> 21.0 | https://registry.terraform.io/modules/terraform-aws-modules/eks/aws |
| terraform-aws-modules/iam/aws (IRSA submodule) | ~> 5.50 | https://registry.terraform.io/modules/terraform-aws-modules/iam/aws |
| External Secrets Operator Helm Chart | 0.13.0 | https://charts.external-secrets.io |

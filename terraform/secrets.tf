# -----------------------------------------------------------------------------
# AWS Secrets Manager – demo secrets that ESO will sync into Kubernetes
# -----------------------------------------------------------------------------

# ── Secret 1: Application configuration (JSON key-value) ─────────────────
# This is the most common pattern – a single AWS secret holding multiple
# key-value pairs encoded as JSON. ESO will extract individual keys into
# separate keys in the Kubernetes Secret.

resource "aws_secretsmanager_secret" "app_config" {
  name                    = "${var.secrets_prefix}/app-config"
  description             = "Application configuration secrets for ESO demo"
  recovery_window_in_days = 7

  tags = merge(local.common_tags, {
    Name = "${var.project_name}-app-config"
  })
}

resource "aws_secretsmanager_secret_version" "app_config" {
  secret_id = aws_secretsmanager_secret.app_config.id
  secret_string = jsonencode({
    DATABASE_URL = "postgresql://appuser:s3cureP@ss!@db.example.com:5432/appdb"
    API_KEY      = "ak-live-7f8d9e0a1b2c3d4e5f6a7b8c"
    JWT_SECRET   = "jwt-super-secret-signing-key-2024"
    REDIS_URL    = "redis://redis.example.com:6379/0"
  })
}

# ── Secret 2: Database credentials (JSON key-value) ──────────────────────
# Demonstrates a second secret that maps to a different ExternalSecret.

resource "aws_secretsmanager_secret" "db_credentials" {
  name                    = "${var.secrets_prefix}/db-credentials"
  description             = "Database credentials for ESO demo"
  recovery_window_in_days = 7

  tags = merge(local.common_tags, {
    Name = "${var.project_name}-db-credentials"
  })
}

resource "aws_secretsmanager_secret_version" "db_credentials" {
  secret_id = aws_secretsmanager_secret.db_credentials.id
  secret_string = jsonencode({
    username = "dbadmin"
    password = "Sup3rS3cur3DbP@ssw0rd!"
    host     = "db.internal.example.com"
    port     = "5432"
    dbname   = "production_db"
  })
}

# ── Secret 3: Plain-text secret (single value) ──────────────────────────
# Demonstrates a simple opaque secret without JSON structure.

resource "aws_secretsmanager_secret" "api_token" {
  name                    = "${var.secrets_prefix}/api-token"
  description             = "Plain API token for ESO demo (plain-text secret)"
  recovery_window_in_days = 7

  tags = merge(local.common_tags, {
    Name = "${var.project_name}-api-token"
  })
}

resource "aws_secretsmanager_secret_version" "api_token" {
  secret_id     = aws_secretsmanager_secret.api_token.id
  secret_string = "tok-live-a1b2c3d4e5f6g7h8i9j0-k1l2m3n4o5"
}

# ── Secret 4: TLS certificate secret (binary / multi-key) ───────────────
# Demonstrates how to store and sync TLS certificates.

resource "aws_secretsmanager_secret" "tls_cert" {
  name                    = "${var.secrets_prefix}/tls-cert"
  description             = "TLS certificate and key for ESO demo"
  recovery_window_in_days = 7

  tags = merge(local.common_tags, {
    Name = "${var.project_name}-tls-cert"
  })
}

resource "aws_secretsmanager_secret_version" "tls_cert" {
  secret_id = aws_secretsmanager_secret.tls_cert.id
  secret_string = jsonencode({
    tls_crt = "-----BEGIN CERTIFICATE-----\nMIICljCCAX4CCQCKz8v9...\n-----END CERTIFICATE-----"
    tls_key = "-----BEGIN PRIVATE KEY-----\nMIIEvgIBADANBgkq...\n-----END PRIVATE KEY-----"
  })
}

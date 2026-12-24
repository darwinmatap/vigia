resource "aws_s3_bucket" "vault" {
  # checkov:skip=CKV_AWS_144: Región única por diseño (ADR 0001); el versioning cubre la recuperación.
  # checkov:skip=CKV2_AWS_62: Malware Protection (paso 2.4) activa por su cuenta las notificaciones del bucket hacia EventBridge.
  # checkov:skip=CKV_AWS_18: El acceso a los documentos se audita con CloudTrail data events (vigia-trail), en vez de server access logs.
  bucket_prefix = "${var.name_prefix}-boveda-"

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_s3_bucket_versioning" "vault" {
  bucket = aws_s3_bucket.vault.id

  versioning_configuration {
    status = "Enabled"
  }
}

# Clave propia: su política decide quién puede descifrar los documentos.
# bucket_key_enabled reduce las llamadas a KMS y su costo.
resource "aws_s3_bucket_server_side_encryption_configuration" "vault" {
  bucket = aws_s3_bucket.vault.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = "aws:kms"
      kms_master_key_id = aws_kms_key.vault.arn
    }
    bucket_key_enabled = true
  }
}

resource "aws_s3_bucket_public_access_block" "vault" {
  bucket = aws_s3_bucket.vault.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_ownership_controls" "vault" {
  bucket = aws_s3_bucket.vault.id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

# Las versiones anteriores y los marcadores de borrado huérfanos se limpian solos.
resource "aws_s3_bucket_lifecycle_configuration" "vault" {
  bucket = aws_s3_bucket.vault.id

  rule {
    id     = "limpieza-versiones"
    status = "Enabled"

    filter {}

    expiration {
      expired_object_delete_marker = true
    }

    noncurrent_version_expiration {
      noncurrent_days = var.noncurrent_version_days
    }

    abort_incomplete_multipart_upload {
      days_after_initiation = 1
    }
  }

  depends_on = [aws_s3_bucket_versioning.vault]
}

resource "aws_s3_bucket_policy" "vault" {
  bucket = aws_s3_bucket.vault.id
  policy = data.aws_iam_policy_document.vault.json

  depends_on = [aws_s3_bucket_public_access_block.vault]
}

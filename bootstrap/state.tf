# Nombre con prefijo: AWS agrega un sufijo único y el ID de cuenta no queda en el nombre.
resource "aws_s3_bucket" "tfstate" {
  # checkov:skip=CKV_AWS_144: Región única por diseño (ADR 0001); el versioning cubre la recuperación.
  # checkov:skip=CKV2_AWS_62: Se evaluará en Fase 6, cuando Vigía monitoree cambios al state.
  # checkov:skip=CKV_AWS_18: El acceso a los objetos se audita con CloudTrail data events (vigia-trail), en vez de server access logs.
  bucket_prefix = "vigia-tfstate-"

  # Evita que un "terraform destroy" accidental borre el state de todo el proyecto.
  lifecycle {
    prevent_destroy = true
  }
}

# Versioning: si el state se corrompe o se borra, se recupera una versión anterior.
resource "aws_s3_bucket_versioning" "tfstate" {
  bucket = aws_s3_bucket.tfstate.id

  versioning_configuration {
    status = "Enabled"
  }
}

# Cifrado con KMS usando la clave administrada por AWS (sin costo mensual fijo).
# bucket_key_enabled reduce las llamadas a KMS y su costo.
resource "aws_s3_bucket_server_side_encryption_configuration" "tfstate" {
  bucket = aws_s3_bucket.tfstate.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "aws:kms"
    }
    bucket_key_enabled = true
  }
}

# Las 4 protecciones contra acceso público.
resource "aws_s3_bucket_public_access_block" "tfstate" {
  bucket = aws_s3_bucket.tfstate.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# Desactiva las ACL: el acceso se controla solo con políticas IAM y de bucket.
resource "aws_s3_bucket_ownership_controls" "tfstate" {
  bucket = aws_s3_bucket.tfstate.id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

# Borra versiones viejas para no acumular costo y limpia subidas incompletas.
resource "aws_s3_bucket_lifecycle_configuration" "tfstate" {
  bucket = aws_s3_bucket.tfstate.id

  rule {
    id     = "limpieza-versiones"
    status = "Enabled"
    filter {}

    noncurrent_version_expiration {
      noncurrent_days = 90
    }

    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }
  }

  # Los planes guardados solo sirven para un apply: se borran a los 7 días.
  rule {
    id     = "planes-guardados"
    status = "Enabled"

    filter {
      prefix = "plans/"
    }

    expiration {
      days = 7
    }

    noncurrent_version_expiration {
      noncurrent_days = 1
    }

    abort_incomplete_multipart_upload {
      days_after_initiation = 1
    }
  }
}

# Política del bucket: rechaza cualquier acceso sin TLS o con TLS anterior a 1.2.
data "aws_iam_policy_document" "tfstate" {
  statement {
    sid       = "DenyInsecureTransport"
    effect    = "Deny"
    actions   = ["s3:*"]
    resources = [aws_s3_bucket.tfstate.arn, "${aws_s3_bucket.tfstate.arn}/*"]

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["false"]
    }
  }

  statement {
    sid       = "DenyOutdatedTLS"
    effect    = "Deny"
    actions   = ["s3:*"]
    resources = [aws_s3_bucket.tfstate.arn, "${aws_s3_bucket.tfstate.arn}/*"]

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    condition {
      test     = "NumericLessThan"
      variable = "s3:TlsVersion"
      values   = ["1.2"]
    }
  }
}

resource "aws_s3_bucket_policy" "tfstate" {
  bucket = aws_s3_bucket.tfstate.id
  policy = data.aws_iam_policy_document.tfstate.json

  # La política se aplica después del bloqueo de acceso público.
  depends_on = [aws_s3_bucket_public_access_block.tfstate]
}

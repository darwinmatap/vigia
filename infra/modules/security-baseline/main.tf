# Bloquea el acceso público a S3 en toda la cuenta, sin importar cómo se configure cada bucket.
resource "aws_s3_account_public_access_block" "this" {
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# Todo volumen EBS nuevo en esta región nace cifrado.
resource "aws_ebs_encryption_by_default" "this" {
  enabled = true
}

# Detecta recursos compartidos con identidades fuera de la cuenta. Sin costo para acceso externo.
# La SCP vigia-proteger-seguridad impide borrarlo: no cambies el nombre.
resource "aws_accessanalyzer_analyzer" "external" {
  analyzer_name = "${var.name_prefix}-acceso-externo"
  type          = "ACCOUNT"
}

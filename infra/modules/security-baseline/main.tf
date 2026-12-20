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


data "aws_caller_identity" "current" {}
data "aws_partition" "current" {}
data "aws_region" "current" {}

locals {
  ssm_settings = "arn:${data.aws_partition.current.partition}:ssm:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:servicesetting"
}

# SSM.7: nadie puede compartir documentos de SSM públicamente.
resource "aws_ssm_service_setting" "documents_public_sharing" {
  setting_id    = "${local.ssm_settings}/ssm/documents/console/public-sharing-permission"
  setting_value = "Disable"
}

# SSM.6: la salida de los scripts de SSM Automation queda en CloudWatch Logs.
resource "aws_ssm_service_setting" "automation_logs" {
  setting_id    = "${local.ssm_settings}/ssm/automation/customer-script-log-destination"
  setting_value = "CloudWatch"
}

# EC2.182: ningún snapshot de EBS se puede compartir públicamente.
resource "aws_ebs_snapshot_block_public_access" "this" {
  state = "block-all-sharing"
}

# EC2.172: bloquea el tráfico de internet gateways en toda la región. Vigía es
# serverless: las Lambda fuera de VPC no se ven afectadas.
resource "aws_vpc_block_public_access_options" "this" {
  internet_gateway_block_mode = "block-bidirectional"
}

# IAM.7: política de contraseñas fuerte. No hay usuarios IAM, pero si alguien
# creara uno, nacería con estas reglas.
resource "aws_iam_account_password_policy" "this" {
  minimum_password_length        = 14
  require_lowercase_characters   = true
  require_uppercase_characters   = true
  require_numbers                = true
  require_symbols                = true
  allow_users_to_change_password = true
  max_password_age               = 90
  password_reuse_prevention      = 24
}

# Se lee aquí, en la raíz, y no dentro de los módulos que usan depends_on (ver el módulo securityhub).
data "aws_partition" "current" {}
# Agrupa en la consola todos los recursos con el tag Project=vigia.
resource "aws_resourcegroups_group" "vigia" {
  name        = "vigia-dev"
  description = "Todos los recursos del proyecto Vigia en dev"

  resource_query {
    query = jsonencode({
      ResourceTypeFilters = ["AWS::AllSupported"]
      TagFilters = [
        {
          Key    = "Project"
          Values = ["vigia"]
        }
      ]
    })
  }
}

module "security_baseline" {
  source = "../../modules/security-baseline"

  name_prefix = "vigia"
}

module "cloudtrail" {
  source = "../../modules/cloudtrail"

  name_prefix       = "vigia"
  state_bucket_name = var.state_bucket_name

  # Accesos a los documentos de la bóveda: quién subió o intentó leer cada uno.
  extra_data_event_buckets = [module.vault.bucket_name]
}

module "guardduty" {
  source = "../../modules/guardduty"
}

module "config" {
  source = "../../modules/config"

  name_prefix      = "vigia"
  logs_bucket_name = module.cloudtrail.logs_bucket
  kms_key_arn      = module.cloudtrail.kms_key_arn

  # Las políticas del bucket y de la clave deben aceptar a Config antes de crear el canal.
  depends_on = [module.cloudtrail]
}

module "securityhub" {
  source = "../../modules/securityhub"

  partition = data.aws_partition.current.partition
  region    = var.aws_region

  # Security Hub CSPM evalúa sus controles con Config: el grabador debe estar activo.
  # Inspector va antes para que Inspector.3 y .4 no se evalúen antes de que exista.
  depends_on = [module.config, module.inspector]
}

# Inspector solo para Lambda (paso 2.6): dependencias del paquete y código propio.
module "inspector" {
  source = "../../modules/inspector"

  account_id = var.allowed_account_id
}

# Bóveda de documentos (paso 2.3). Nada se lee hasta que GuardDuty lo marque como limpio.
# Solo la Lambda de subida (2.5) y GuardDuty pueden escribir en ella.
module "vault" {
  source = "../../modules/vault"

  name_prefix           = "vigia"
  writer_role_arns      = [module.upload.role_arn]
  extra_log_group_names = [module.upload.log_group_name]
}

# Lambda que firma las subidas a la bóveda (paso 2.5). Se invoca solo por IAM.
module "upload" {
  source = "../../modules/upload"

  name_prefix   = "vigia"
  source_file   = "${path.root}/../../../app/upload/src/app.py"
  bucket_name   = module.vault.bucket_name
  bucket_arn    = module.vault.bucket_arn
  kms_key_arn   = module.vault.kms_key_arn
  upload_prefix = module.vault.upload_prefix

  # Medido el 28 dic 2026: con 128 MB usaba 97 MB (76 %) y el primer arranque tardaba 2,8 s.
  # 256 MB deja margen si AWS actualiza boto3 en el runtime, y da más CPU al arrancar.
  memory_size = 256
}

# Lab de detección (paso 1.6). Se enciende y se apaga con var.enable_lab.
module "lab" {
  source = "../../modules/lab"
  count  = var.enable_lab ? 1 : 0

  name_prefix = "vigia"
}

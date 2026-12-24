resource "aws_kms_key" "vault" {
  description             = "Cifra los documentos de la boveda de ${var.name_prefix}"
  enable_key_rotation     = true
  deletion_window_in_days = 30
  policy                  = data.aws_iam_policy_document.kms.json

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_kms_alias" "vault" {
  name          = "alias/${var.name_prefix}-boveda"
  target_key_id = aws_kms_key.vault.key_id
}

# Por ahora solo la administración por IAM. Cada servicio que deba usar la clave
# (Malware Protection en el 2.4, la Lambda en el 2.5) recibe el permiso en su propio rol,
# limitado a peticiones que pasen por S3.
data "aws_iam_policy_document" "kms" {
  # checkov:skip=CKV_AWS_109: Patrón por defecto de AWS: la key policy delega el control de esta clave a IAM; sin esto la clave queda inadministrable.
  # checkov:skip=CKV_AWS_111: Mismo motivo; el uso de la clave se otorga rol por rol y solo vía S3.
  # checkov:skip=CKV_AWS_356: En una key policy, Resource "*" se refiere solo a esta clave.
  statement {
    sid       = "AdministracionPorIAM"
    actions   = ["kms:*"]
    resources = ["*"]

    principals {
      type        = "AWS"
      identifiers = ["arn:${local.partition}:iam::${local.account_id}:root"]
    }
  }
}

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

# La administración se delega a IAM. Malware Protection (2.4) y la Lambda (2.5) reciben
# el uso de la clave en su propio rol, limitado a peticiones que pasen por S3.
# CloudWatch Logs, que no tiene rol, se autoriza aquí y solo para log groups con nombre.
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

  statement {
    sid = "CloudWatchLogsCifraLosEventosDeEscaneo"
    actions = [
      "kms:Encrypt*",
      "kms:Decrypt*",
      "kms:ReEncrypt*",
      "kms:GenerateDataKey*",
      "kms:Describe*",
    ]
    resources = ["*"]

    principals {
      type        = "Service"
      identifiers = ["logs.${local.region}.amazonaws.com"]
    }

    condition {
      test     = "ArnEquals"
      variable = "kms:EncryptionContext:aws:logs:arn"
      values   = [local.malware_log_group_arn]
    }
  }

  # Log groups de otros módulos que usan esta clave, como el de la Lambda de subida (2.5).
  dynamic "statement" {
    for_each = length(var.extra_log_group_names) > 0 ? [1] : []

    content {
      sid = "CloudWatchLogsCifraOtrosLogGroups"
      actions = [
        "kms:Encrypt*",
        "kms:Decrypt*",
        "kms:ReEncrypt*",
        "kms:GenerateDataKey*",
        "kms:Describe*",
      ]
      resources = ["*"]

      principals {
        type        = "Service"
        identifiers = ["logs.${local.region}.amazonaws.com"]
      }

      condition {
        test     = "ArnEquals"
        variable = "kms:EncryptionContext:aws:logs:arn"
        values   = [for name in var.extra_log_group_names : "arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:${name}"]
      }
    }
  }
}

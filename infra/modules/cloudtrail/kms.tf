resource "aws_kms_key" "trail" {
  description             = "Cifra los logs de CloudTrail de ${var.name_prefix}"
  enable_key_rotation     = true
  deletion_window_in_days = 30
  policy                  = data.aws_iam_policy_document.kms.json

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_kms_alias" "trail" {
  name          = "alias/${var.name_prefix}-cloudtrail"
  target_key_id = aws_kms_key.trail.key_id
}

data "aws_iam_policy_document" "kms" {
  # checkov:skip=CKV_AWS_109: Patrón por defecto de AWS: la key policy delega el control de esta clave a IAM; sin esto la clave queda inadministrable.
  # checkov:skip=CKV_AWS_111: Mismo motivo; la escritura de CloudTrail está acotada por aws:SourceArn.
  # checkov:skip=CKV_AWS_356: En una key policy, Resource "*" se refiere solo a esta clave.
  # Sin esta declaración la clave quedaría inadministrable: delega su control a IAM.
  statement {
    sid       = "AdministracionPorIAM"
    actions   = ["kms:*"]
    resources = ["*"]

    principals {
      type        = "AWS"
      identifiers = ["arn:${local.partition}:iam::${local.account_id}:root"]
    }
  }

  # CloudTrail cifra logs y digest, pero solo cuando la petición viene de nuestro trail.
  statement {
    sid       = "CloudTrailCifraSoloNuestroTrail"
    actions   = ["kms:GenerateDataKey*"]
    resources = ["*"]

    principals {
      type        = "Service"
      identifiers = ["cloudtrail.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:SourceArn"
      values   = [local.trail_arn]
    }

    condition {
      test     = "StringLike"
      variable = "kms:EncryptionContext:aws:cloudtrail:arn"
      values   = ["arn:${local.partition}:cloudtrail:*:${local.account_id}:trail/*"]
    }
  }

  statement {
    sid       = "CloudTrailDescribeKey"
    actions   = ["kms:DescribeKey"]
    resources = ["*"]

    principals {
      type        = "Service"
      identifiers = ["cloudtrail.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:SourceArn"
      values   = [local.trail_arn]
    }
  }

  # Config entrega en este mismo bucket (opción A del 1.5) y AWS exige que pueda
  # descifrar. Se limita al Config de esta cuenta y esta región.
  statement {
    sid       = "ConfigCifraYDescifra"
    actions   = ["kms:Decrypt", "kms:GenerateDataKey"]
    resources = ["*"]

    principals {
      type        = "Service"
      identifiers = ["config.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [local.account_id]
    }

    condition {
      test     = "ArnLike"
      variable = "aws:SourceArn"
      values   = ["arn:${local.partition}:config:${local.region}:${local.account_id}:*"]
    }
  }
}

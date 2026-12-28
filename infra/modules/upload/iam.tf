# Confianza: solo el servicio Lambda asume este rol.
data "aws_iam_policy_document" "trust" {
  statement {
    sid     = "LambdaAsumeElRol"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["lambda.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "upload" {
  name                 = local.function_name
  description          = "Lambda que firma las subidas a la boveda. Solo escribe en la ruta de subidas"
  assume_role_policy   = data.aws_iam_policy_document.trust.json
  max_session_duration = 3600
}

# La URL prefirmada se firma con las credenciales de este rol: estos permisos son
# exactamente lo que el cliente puede hacer con ella. Por eso no hay nada más.
data "aws_iam_policy_document" "permissions" {
  statement {
    sid       = "SubirSoloEnLaRutaDeSubidas"
    actions   = ["s3:PutObject"]
    resources = ["${var.bucket_arn}/${var.upload_prefix}*"]
  }

  # Cifrar con la clave de la bóveda solo a través de S3 y solo para este bucket.
  # Con S3 Bucket Key, el contexto de cifrado es el ARN del bucket.
  statement {
    sid       = "CifrarConLaClaveDeLaBoveda"
    actions   = ["kms:GenerateDataKey"]
    resources = [var.kms_key_arn]

    condition {
      test     = "StringEquals"
      variable = "kms:ViaService"
      values   = ["s3.${local.region}.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "kms:EncryptionContext:aws:s3:arn"
      values   = [var.bucket_arn]
    }
  }

  # El log group lo crea Terraform: la Lambda solo escribe en él.
  statement {
    sid       = "EscribirSusLogs"
    actions   = ["logs:CreateLogStream", "logs:PutLogEvents"]
    resources = ["${aws_cloudwatch_log_group.upload.arn}:*"]
  }
}

resource "aws_iam_role_policy" "upload" {
  name   = "firmar-subidas-a-la-boveda"
  role   = aws_iam_role.upload.id
  policy = data.aws_iam_policy_document.permissions.json
}

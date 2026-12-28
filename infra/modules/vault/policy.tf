# Política de la bóveda: solo denegaciones. Aplican a todos, administradores incluidos.
# Las excepciones son el rol de Malware Protection (2.4), solo en lo que necesita: leer
# para escanear, etiquetar el resultado y escribir su objeto de validación; y los roles
# de var.writer_role_arns (la Lambda de subida, 2.5), solo para escribir en la ruta de subidas.
data "aws_iam_policy_document" "vault" {
  statement {
    sid       = "DenegarTransporteInseguro"
    effect    = "Deny"
    actions   = ["s3:*"]
    resources = [aws_s3_bucket.vault.arn, "${aws_s3_bucket.vault.arn}/*"]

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
    sid       = "DenegarTLSAntiguo"
    effect    = "Deny"
    actions   = ["s3:*"]
    resources = [aws_s3_bucket.vault.arn, "${aws_s3_bucket.vault.arn}/*"]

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

  # Nada se lee sin el resultado limpio de GuardDuty. Un objeto sin la etiqueta
  # (recién subido o sin escanear) también queda bloqueado: falla cerrado.
  statement {
    sid       = "DenegarLecturaSinEscaneoLimpio"
    effect    = "Deny"
    actions   = ["s3:GetObject", "s3:GetObjectVersion"]
    resources = ["${aws_s3_bucket.vault.arn}/*"]

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    condition {
      test     = "StringNotEquals"
      variable = "s3:ExistingObjectTag/${local.scan_tag_key}"
      values   = ["NO_THREATS_FOUND"]
    }

    # GuardDuty sí lee: es quien escanea.
    condition {
      test     = "ArnNotEquals"
      variable = "aws:PrincipalArn"
      values   = [aws_iam_role.malware_protection.arn]
    }
  }

  # Nadie cambia ni borra etiquetas de los documentos, salvo GuardDuty al escribir el resultado.
  statement {
    sid    = "DenegarCambiosDeEtiquetas"
    effect = "Deny"
    actions = [
      "s3:PutObjectTagging",
      "s3:PutObjectVersionTagging",
      "s3:DeleteObjectTagging",
      "s3:DeleteObjectVersionTagging",
    ]
    resources = ["${aws_s3_bucket.vault.arn}/*"]

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    condition {
      test     = "ArnNotEquals"
      variable = "aws:PrincipalArn"
      values   = [aws_iam_role.malware_protection.arn]
    }
  }

  # Nadie sube un documento con la etiqueta del escaneo ya puesta (por ejemplo, "limpio").
  statement {
    sid       = "DenegarAutoetiquetadoAlSubir"
    effect    = "Deny"
    actions   = ["s3:PutObject"]
    resources = ["${aws_s3_bucket.vault.arn}/*"]

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    condition {
      test     = "ForAnyValue:StringEquals"
      variable = "s3:RequestObjectTagKeys"
      values   = [local.scan_tag_key]
    }
  }

  # Solo se escribe dentro de la ruta de subidas. GuardDuty escribe además su objeto
  # de validación en la raíz; su rol no tiene permiso para escribir nada más.
  statement {
    sid           = "DenegarEscrituraFueraDeLaRuta"
    effect        = "Deny"
    actions       = ["s3:PutObject"]
    not_resources = ["${aws_s3_bucket.vault.arn}/${var.upload_prefix}*"]

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    condition {
      test     = "ArnNotEquals"
      variable = "aws:PrincipalArn"
      values   = [aws_iam_role.malware_protection.arn]
    }
  }

  # Nadie sube directo, administradores incluidos: solo la Lambda de subida y GuardDuty
  # escriben. Así toda subida pasa por la Lambda, que valida tipo y tamaño y elige un nombre
  # aleatorio. Si var.writer_role_arns queda vacía, solo GuardDuty escribe: falla cerrado.
  statement {
    sid       = "DenegarEscrituraDirecta"
    effect    = "Deny"
    actions   = ["s3:PutObject"]
    resources = ["${aws_s3_bucket.vault.arn}/*"]

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    condition {
      test     = "ArnNotEquals"
      variable = "aws:PrincipalArn"
      values   = concat([aws_iam_role.malware_protection.arn], var.writer_role_arns)
    }
  }

  # El cifrado lo decide el bucket (clave propia), nunca el cliente.
  statement {
    sid       = "DenegarCifradoElegidoPorElCliente"
    effect    = "Deny"
    actions   = ["s3:PutObject"]
    resources = ["${aws_s3_bucket.vault.arn}/*"]

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    condition {
      test     = "Null"
      variable = "s3:x-amz-server-side-encryption"
      values   = ["false"]
    }
  }

  # SSE-C (clave del cliente) tampoco: Malware Protection no puede escanear esos objetos.
  statement {
    sid       = "DenegarClaveDelCliente"
    effect    = "Deny"
    actions   = ["s3:PutObject"]
    resources = ["${aws_s3_bucket.vault.arn}/*"]

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    condition {
      test     = "Null"
      variable = "s3:x-amz-server-side-encryption-customer-algorithm"
      values   = ["false"]
    }
  }
}

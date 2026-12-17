# Confianza: solo jobs que usan el environment "prod", que exige tu aprobación manual.
data "aws_iam_policy_document" "gha_apply_trust" {
  statement {
    sid     = "GitHubActionsProdEnvironment"
    effect  = "Allow"
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [aws_iam_openid_connect_provider.github.arn]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:sub"
      values   = ["repo:${var.github_owner}@${var.github_owner_id}/${var.github_repo}@${var.github_repo_id}:environment:prod"]
    }
  }
}

resource "aws_iam_role" "gha_apply" {
  # checkov:skip=CKV_AWS_274: Riesgo aceptado #6 hasta Fase 8; mitigado con aprobacion manual, cuenta aislada y denegaciones explicitas.
  name                 = "vigia-gha-apply"
  description          = "Rol del pipeline para terraform apply. Solo environment prod con aprobacion manual."
  assume_role_policy   = data.aws_iam_policy_document.gha_apply_trust.json
  max_session_duration = 3600
}

resource "aws_iam_role_policy_attachment" "gha_apply_admin" {
  # checkov:skip=CKV_AWS_274: Riesgo aceptado #6 hasta Fase 8; mitigado con aprobacion manual, cuenta aislada y denegaciones explicitas.
  role       = aws_iam_role.gha_apply.name
  policy_arn = "arn:aws:iam::aws:policy/AdministratorAccess"
}

# Barandas: lo que el pipeline nunca puede hacer, aunque tenga AdministratorAccess.
data "aws_iam_policy_document" "gha_apply_guardrails" {
  # No puede modificar su propia identidad ni la del plan: evita que un workflow se dé más poder.
  statement {
    sid     = "DenyPipelineIdentityChanges"
    effect  = "Deny"
    actions = ["iam:*"]
    resources = [
      aws_iam_role.gha_plan.arn,
      aws_iam_role.gha_apply.arn,
      aws_iam_openid_connect_provider.github.arn,
    ]
  }

  # Coherente con el ADR 0001: nada de credenciales de larga duración.
  statement {
    sid    = "DenyLongLivedCredentials"
    effect = "Deny"
    actions = [
      "iam:CreateUser",
      "iam:CreateAccessKey",
      "iam:CreateLoginProfile",
      "iam:UpdateLoginProfile",
    ]
    resources = ["*"]
  }

  # El bucket del state se gestiona solo desde bootstrap. El pipeline lee y escribe el state, pero no puede debilitar el bucket.
  statement {
    sid    = "ProtectStateBucketConfiguration"
    effect = "Deny"
    actions = [
      "s3:DeleteBucket",
      "s3:PutBucketPolicy",
      "s3:DeleteBucketPolicy",
      "s3:PutBucketVersioning",
      "s3:PutLifecycleConfiguration",
      "s3:PutEncryptionConfiguration",
      "s3:PutBucketPublicAccessBlock",
    ]
    resources = [aws_s3_bucket.tfstate.arn]
  }

  # Nadie desde el pipeline puede borrar versiones del state: el historial es la red de seguridad.
  statement {
    sid       = "ProtectStateHistory"
    effect    = "Deny"
    actions   = ["s3:DeleteObjectVersion"]
    resources = ["${aws_s3_bucket.tfstate.arn}/*"]
  }
}

resource "aws_iam_role_policy" "gha_apply_guardrails" {
  name   = "barandas"
  role   = aws_iam_role.gha_apply.id
  policy = data.aws_iam_policy_document.gha_apply_guardrails.json
}

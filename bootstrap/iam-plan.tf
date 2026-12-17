# Confianza: solo workflows disparados por pull requests de este repositorio.
data "aws_iam_policy_document" "gha_plan_trust" {
  statement {
    sid     = "GitHubActionsPullRequests"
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
      values   = ["repo:${var.github_owner}@${var.github_owner_id}/${var.github_repo}@${var.github_repo_id}:pull_request"]
    }
  }
}

resource "aws_iam_role" "gha_plan" {
  name                 = "vigia-gha-plan"
  description          = "Rol del pipeline para terraform plan en pull requests. Solo lectura de configuracion."
  assume_role_policy   = data.aws_iam_policy_document.gha_plan_trust.json
  max_session_duration = 3600
}

# Lectura de configuración de toda la cuenta, necesaria para que el plan compare el código con lo real.
resource "aws_iam_role_policy_attachment" "gha_plan_readonly" {
  role       = aws_iam_role.gha_plan.name
  policy_arn = "arn:aws:iam::aws:policy/ReadOnlyAccess"
}

# Permisos sobre el state y límites a la lectura de datos.
data "aws_iam_policy_document" "gha_plan_state" {
  # Hacer plan también bloquea el state: necesita crear y borrar el lockfile.
  statement {
    sid       = "TerraformLockfile"
    effect    = "Allow"
    actions   = ["s3:PutObject", "s3:DeleteObject"]
    resources = ["${aws_s3_bucket.tfstate.arn}/*.tflock"]
  }

  # ReadOnlyAccess permite leer objetos de cualquier bucket. Se niega todo salvo el bucket del state.
  statement {
    sid           = "DenyReadingObjectsOutsideState"
    effect        = "Deny"
    actions       = ["s3:GetObject", "s3:GetObjectVersion"]
    not_resources = ["${aws_s3_bucket.tfstate.arn}/*"]
  }

  # Lectura de datos de aplicación y secretos: nunca desde el rol de plan.
  statement {
    sid    = "DenyApplicationDataReads"
    effect = "Deny"
    actions = [
      "dynamodb:GetItem",
      "dynamodb:BatchGetItem",
      "dynamodb:Query",
      "dynamodb:Scan",
      "secretsmanager:GetSecretValue",
    ]
    resources = ["*"]
  }
}

resource "aws_iam_role_policy" "gha_plan_state" {
  name   = "terraform-state-y-limites"
  role   = aws_iam_role.gha_plan.id
  policy = data.aws_iam_policy_document.gha_plan_state.json
}

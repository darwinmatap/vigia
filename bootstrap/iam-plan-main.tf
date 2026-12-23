# Rol del job de plan que corre en main, antes de tu aprobación del apply.
# Es un rol aparte del de los PRs: así el código de un PR nunca puede escribir el plan que después se aplica.
data "aws_iam_policy_document" "gha_plan_main_trust" {
  statement {
    sid     = "GitHubActionsMainBranch"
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
      values   = ["repo:${var.github_owner}@${var.github_owner_id}/${var.github_repo}@${var.github_repo_id}:ref:refs/heads/main"]
    }
  }
}

resource "aws_iam_role" "gha_plan_main" {
  name                 = "vigia-gha-plan-main"
  description          = "Rol del pipeline para terraform plan en main. Solo lectura y escritura de planes guardados."
  assume_role_policy   = data.aws_iam_policy_document.gha_plan_main_trust.json
  max_session_duration = 3600
}

# Misma lectura de configuración que el rol de los PRs.
resource "aws_iam_role_policy_attachment" "gha_plan_main_readonly" {
  role       = aws_iam_role.gha_plan_main.name
  policy_arn = "arn:aws:iam::aws:policy/ReadOnlyAccess"
}

# Mismos límites que el rol de los PRs: lockfile del state, y nada de leer datos de aplicación ni secretos.
resource "aws_iam_role_policy" "gha_plan_main_state" {
  name   = "terraform-state-y-limites"
  role   = aws_iam_role.gha_plan_main.id
  policy = data.aws_iam_policy_document.gha_plan_state.json
}

# Lo único que este rol agrega: guardar el plan para que el job de apply lo use tal cual.
data "aws_iam_policy_document" "gha_plan_main_saved_plans" {
  statement {
    sid       = "WriteSavedPlans"
    effect    = "Allow"
    actions   = ["s3:PutObject"]
    resources = ["${aws_s3_bucket.tfstate.arn}/plans/*"]
  }
}

resource "aws_iam_role_policy" "gha_plan_main_saved_plans" {
  name   = "planes-guardados"
  role   = aws_iam_role.gha_plan_main.id
  policy = data.aws_iam_policy_document.gha_plan_main_saved_plans.json
}

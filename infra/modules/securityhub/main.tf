data "aws_partition" "current" {}
data "aws_region" "current" {}

# La SCP vigia-proteger-seguridad impide desactivar Security Hub y sus estándares.
resource "aws_securityhub_account" "this" {
  # Sin los estándares por defecto: solo activamos lo que elegimos abajo.
  enable_default_standards = false
  # Un hallazgo por control, aunque el control pertenezca a varios estándares.
  control_finding_generator = "SECURITY_CONTROL"
  # Los controles que AWS agregue a FSBP se activan solos.
  auto_enable_controls = true
}

resource "aws_securityhub_standards_subscription" "fsbp" {
  standards_arn = "arn:${data.aws_partition.current.partition}:securityhub:${data.aws_region.current.region}::standards/aws-foundational-security-best-practices/v/1.0.0"

  depends_on = [aws_securityhub_account.this]
}

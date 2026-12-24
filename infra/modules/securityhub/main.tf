# Sin data sources a propósito: este módulo se llama con depends_on, y Terraform posterga
# hasta el apply los data sources de un módulo así cada vez que algo de lo que depende
# tiene cambios. El ARN del estándar quedaba desconocido y el plan proponía reemplazar
# la suscripción a FSBP. La partición y la región llegan como variables.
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
  standards_arn = "arn:${var.partition}:securityhub:${var.region}::standards/aws-foundational-security-best-practices/v/1.0.0"

  depends_on = [aws_securityhub_account.this]
}

locals {
  # Controles de FSBP que no aplican al diseño actual. Cada uno dice por qué y cuándo reevaluarlo.
  disabled_controls = {
    "Inspector.1"  = "Sin instancias EC2: Vigia es serverless. Reevaluar si se agregan instancias."
    "Inspector.2"  = "Sin repositorios ECR: las Lambda se despliegan como zip."
    "Inspector.3"  = "Sin Lambda todavia. Reevaluar en la Fase 2."
    "Inspector.4"  = "Sin Lambda todavia. Reevaluar en la Fase 2."
    "GuardDuty.7"  = "Sin clusters EKS."
    "GuardDuty.11" = "Runtime Monitoring requiere agentes y no hay cargas donde instalarlos."
    "GuardDuty.12" = "Sin ECS."
    "GuardDuty.13" = "Sin instancias EC2."
    "Macie.1"      = "Los datos personales se detectan con Comprehend en la Fase 3. Reevaluar Macie entonces."
  }
}

resource "aws_securityhub_standards_control_association" "disabled" {
  for_each = local.disabled_controls

  standards_arn       = aws_securityhub_standards_subscription.fsbp.standards_arn
  security_control_id = each.key
  association_status  = "DISABLED"
  updated_reason      = each.value
}

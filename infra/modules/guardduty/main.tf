locals {
  # Cada protección se declara explícitamente: lo activo es lo que se revisó en el PR,
  # no un valor por defecto de AWS que puede cambiar.
  # Runtime Monitoring necesita agentes, y no hay cargas donde instalarlos.
  features = {
    S3_DATA_EVENTS         = "ENABLED"
    EKS_AUDIT_LOGS         = "ENABLED"
    EBS_MALWARE_PROTECTION = "ENABLED"
    RDS_LOGIN_EVENTS       = "ENABLED"
    LAMBDA_NETWORK_LOGS    = "ENABLED"
    RUNTIME_MONITORING     = "DISABLED"
    # Detección para Bedrock: se activa junto con Bedrock, que es cuando habrá algo que analizar.
    AI_PROTECTION = "DISABLED"
  }
}

# La SCP vigia-proteger-seguridad impide borrar este detector.
resource "aws_guardduty_detector" "this" {
  # checkov:skip=CKV2_AWS_3: Una sola cuenta miembro y sin cuenta de seguridad delegada (riesgo aceptado); solo us-east-1 porque la SCP niega las demás regiones.
  enable                       = true
  finding_publishing_frequency = "FIFTEEN_MINUTES"
}

resource "aws_guardduty_detector_feature" "this" {
  for_each = local.features

  detector_id = aws_guardduty_detector.this.id
  name        = each.key
  status      = each.value
}

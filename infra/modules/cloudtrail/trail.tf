resource "aws_cloudtrail" "this" {
  # checkov:skip=CKV2_AWS_10: La detección sobre eventos llega en la Fase 6 con EventBridge; CloudWatch Logs agregaría costo de ingesta sin uso hoy.
  # checkov:skip=CKV_AWS_252: No se usan notificaciones SNS por cada entrega de logs.
  name                          = local.trail_name
  s3_bucket_name                = aws_s3_bucket.logs.id
  kms_key_id                    = aws_kms_key.trail.arn
  is_multi_region_trail         = true
  include_global_service_events = true
  enable_log_file_validation    = true
  enable_logging                = true

  advanced_event_selector {
    name = "Eventos de administracion"

    field_selector {
      field  = "eventCategory"
      equals = ["Management"]
    }
  }

  advanced_event_selector {
    name = "Objetos del state y de la boveda"

    field_selector {
      field  = "eventCategory"
      equals = ["Data"]
    }

    field_selector {
      field  = "resources.type"
      equals = ["AWS::S3::Object"]
    }

    field_selector {
      field       = "resources.ARN"
      starts_with = [for b in concat([var.state_bucket_name], var.extra_data_event_buckets) : "arn:${local.partition}:s3:::${b}/"]
    }
  }

  # CloudTrail valida al crearse que puede escribir en el bucket: la política debe existir antes.
  depends_on = [aws_s3_bucket_policy.logs]
}

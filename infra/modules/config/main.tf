# Rol vinculado al servicio: sus permisos los mantiene AWS, no nosotros.
resource "aws_iam_service_linked_role" "config" {
  aws_service_name = "config.amazonaws.com"
}

# La SCP vigia-proteger-seguridad impide borrar el grabador y el canal de entrega:
# sus nombres son definitivos.
resource "aws_config_configuration_recorder" "this" {
  name     = "${var.name_prefix}-config"
  role_arn = aws_iam_service_linked_role.config.arn

  recording_group {
    all_supported = true
    # Los recursos globales, como IAM, se graban una sola vez. Se hace aquí
    # porque us-east-1 es la única región del proyecto.
    include_global_resource_types = true
  }

  recording_mode {
    recording_frequency = "CONTINUOUS"
  }
}

resource "aws_config_delivery_channel" "this" {
  name           = "${var.name_prefix}-config"
  s3_bucket_name = var.logs_bucket_name
  s3_kms_key_arn = var.kms_key_arn

  depends_on = [aws_config_configuration_recorder.this]
}

# Config empieza a grabar solo cuando ya tiene dónde entregar.
resource "aws_config_configuration_recorder_status" "this" {
  name       = aws_config_configuration_recorder.this.name
  is_enabled = true

  depends_on = [aws_config_delivery_channel.this]
}

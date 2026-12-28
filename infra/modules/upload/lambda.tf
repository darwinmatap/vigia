# El zip lleva solo app.py: boto3 viene incluido en el runtime de Lambda, así que
# ninguna dependencia de terceros llega a producción.
# output_file_mode fija los permisos del archivo dentro del zip para que el hash sea el
# mismo en cualquier máquina; si cambiara entre planes, la Lambda se actualizaría sin motivo.
data "archive_file" "upload" {
  type             = "zip"
  source_file      = var.source_file
  output_path      = "${path.root}/build/${local.function_name}.zip"
  output_file_mode = "0644"
}

resource "aws_cloudwatch_log_group" "upload" {
  name              = local.log_group_name
  retention_in_days = var.log_retention_days
  kms_key_id        = var.kms_key_arn
}

resource "aws_lambda_function" "upload" {
  # checkov:skip=CKV_AWS_117: Sin VPC: firmar la subida es un cálculo local y la función no se conecta a ningún recurso de red.
  # checkov:skip=CKV_AWS_116: Sin cola de fallidos: se invoca de forma síncrona y quien llama recibe el error.
  # checkov:skip=CKV_AWS_115: Sin concurrencia reservada: el límite de la cuenta es 10 y no permite reservar. Se reevalúa en la Fase 4.
  # checkov:skip=CKV_AWS_173: Las variables de entorno no contienen secretos (bucket, ruta y límites); quedan cifradas con la clave administrada por AWS.
  # checkov:skip=CKV_AWS_50: Sin X-Ray: la función no llama a otros servicios, no hay nada que trazar.
  # checkov:skip=CKV_AWS_272: Sin firma de código por ahora: la integridad la da el sha256 del zip que viaja junto al plan aprobado. Se reevalúa más adelante.
  function_name = local.function_name
  description   = "Firma subidas a la boveda con un POST prefirmado. Invocacion solo por IAM"
  role          = aws_iam_role.upload.arn

  runtime       = "python3.14"
  architectures = ["arm64"]
  handler       = "app.handler"
  memory_size   = var.memory_size
  timeout       = var.timeout

  filename         = data.archive_file.upload.output_path
  source_code_hash = data.archive_file.upload.output_base64sha256

  environment {
    variables = {
      BUCKET_NAME     = var.bucket_name
      UPLOAD_PREFIX   = var.upload_prefix
      MAX_BYTES       = tostring(var.max_bytes)
      URL_TTL_SECONDS = tostring(var.url_ttl_seconds)
    }
  }

  logging_config {
    log_format = "Text"
    log_group  = aws_cloudwatch_log_group.upload.name
  }

  # Los permisos de logs deben existir antes de la primera invocación.
  depends_on = [aws_iam_role_policy.upload]
}

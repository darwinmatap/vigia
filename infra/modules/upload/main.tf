# Lambda que firma las subidas a la bóveda (paso 2.5). Nunca toca los bytes del documento:
# devuelve un POST prefirmado y el cliente sube directo a S3. Se invoca solo por IAM.
# Este módulo no debe llamarse con depends_on: tiene data sources (ver el módulo securityhub).
data "aws_region" "current" {}

locals {
  region        = data.aws_region.current.region
  function_name = "${var.name_prefix}-upload"

  # El nombre del log group se conoce antes de crearlo: la clave de la bóveda lo
  # necesita en su key policy para que CloudWatch Logs cifre solo este log group.
  log_group_name = "/aws/lambda/${local.function_name}"
}

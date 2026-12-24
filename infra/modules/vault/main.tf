# Este módulo no debe llamarse con depends_on: tiene data sources (ver el módulo securityhub).
data "aws_caller_identity" "current" {}
data "aws_partition" "current" {}
data "aws_region" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id
  partition  = data.aws_partition.current.partition
  region     = data.aws_region.current.region

  # Etiqueta que escribe GuardDuty Malware Protection con el resultado de cada escaneo.
  scan_tag_key = "GuardDutyMalwareScanStatus"

  # Log group de los eventos de Malware Protection. Su ARN se conoce antes de crearlo:
  # la key policy lo usa para que CloudWatch Logs cifre solo ese log group.
  malware_log_group_name = "/aws/events/${var.name_prefix}-malware-protection"
  malware_log_group_arn  = "arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:${local.malware_log_group_name}"
}

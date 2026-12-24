data "aws_caller_identity" "current" {}
data "aws_partition" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id
  partition  = data.aws_partition.current.partition

  # Etiqueta que escribe GuardDuty Malware Protection con el resultado de cada escaneo.
  scan_tag_key = "GuardDutyMalwareScanStatus"
}

data "aws_caller_identity" "current" {}
data "aws_partition" "current" {}
data "aws_region" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id
  partition  = data.aws_partition.current.partition
  region     = data.aws_region.current.region
  trail_name = "${var.name_prefix}-trail"

  # El ARN del trail se conoce antes de crearlo. La clave y el bucket lo usan
  # para aceptar solo a nuestro trail (aws:SourceArn), contra el "confused deputy".
  trail_arn = "arn:${local.partition}:cloudtrail:${local.region}:${local.account_id}:trail/${local.trail_name}"
}

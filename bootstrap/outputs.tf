output "tfstate_bucket" {
  description = "Nombre del bucket del state, para configurar el backend."
  value       = aws_s3_bucket.tfstate.bucket
}

output "gha_plan_main_role_arn" {
  description = "ARN del rol de plan en main, para el secret AWS_PLAN_MAIN_ROLE_ARN."
  value       = aws_iam_role.gha_plan_main.arn
}

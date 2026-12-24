output "bucket_name" {
  description = "Nombre del bucket de la bóveda"
  value       = aws_s3_bucket.vault.id
}

output "bucket_arn" {
  description = "ARN del bucket de la bóveda"
  value       = aws_s3_bucket.vault.arn
}

output "kms_key_arn" {
  description = "ARN de la clave que cifra los documentos"
  value       = aws_kms_key.vault.arn
}

output "upload_prefix" {
  description = "Única ruta donde se permite escribir"
  value       = var.upload_prefix
}

output "malware_protection_plan_id" {
  description = "ID del plan de GuardDuty Malware Protection de la bóveda"
  value       = aws_guardduty_malware_protection_plan.vault.id
}

output "malware_protection_log_group" {
  description = "Log group con los eventos de Malware Protection"
  value       = aws_cloudwatch_log_group.malware_protection.name
}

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

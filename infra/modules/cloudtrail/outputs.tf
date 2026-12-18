output "trail_arn" {
  description = "ARN del trail"
  value       = aws_cloudtrail.this.arn
}

output "logs_bucket" {
  description = "Bucket donde CloudTrail entrega los logs"
  value       = aws_s3_bucket.logs.id
}

output "kms_key_arn" {
  description = "ARN de la clave que cifra los logs"
  value       = aws_kms_key.trail.arn
}

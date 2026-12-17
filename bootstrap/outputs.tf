output "tfstate_bucket" {
  description = "Nombre del bucket del state, para configurar el backend."
  value       = aws_s3_bucket.tfstate.bucket
}

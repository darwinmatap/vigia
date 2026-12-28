output "resource_types" {
  description = "Tipos de recurso que Inspector escanea en la cuenta"
  value       = aws_inspector2_enabler.this.resource_types
}

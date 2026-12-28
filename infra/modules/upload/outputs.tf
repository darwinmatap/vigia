output "function_name" {
  description = "Nombre de la Lambda de subida"
  value       = aws_lambda_function.upload.function_name
}

output "function_arn" {
  description = "ARN de la Lambda de subida"
  value       = aws_lambda_function.upload.arn
}

output "role_arn" {
  description = "Rol de la Lambda: el único, además de GuardDuty, que puede escribir en la bóveda"
  value       = aws_iam_role.upload.arn
}

# Sale de un local y no del recurso: así la bóveda puede usarlo en su key policy
# antes de que exista el log group, sin crear un ciclo entre los módulos.
output "log_group_name" {
  description = "Log group de la Lambda, cifrado con la clave de la bóveda"
  value       = local.log_group_name
}

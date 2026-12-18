output "access_analyzer_arn" {
  description = "ARN del analizador de acceso externo"
  value       = aws_accessanalyzer_analyzer.external.arn
}

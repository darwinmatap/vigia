variable "aws_region" {
  description = "Región única del proyecto."
  type        = string
  default     = "us-east-1"
}

variable "allowed_account_id" {
  description = "Única cuenta donde se permite aplicar este código (vigia-dev)."
  type        = string

  validation {
    condition     = can(regex("^[0-9]{12}$", var.allowed_account_id))
    error_message = "Debe ser un ID de cuenta AWS de 12 dígitos."
  }
}
variable "state_bucket_name" {
  description = "Nombre del bucket del state de Terraform, para auditar sus objetos con CloudTrail"
  type        = string
}

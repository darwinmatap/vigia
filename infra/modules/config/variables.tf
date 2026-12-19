variable "name_prefix" {
  description = "Prefijo para nombrar los recursos del módulo"
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9-]{3,32}$", var.name_prefix))
    error_message = "Usa de 3 a 32 caracteres: minúsculas, números o guiones."
  }
}

variable "logs_bucket_name" {
  description = "Bucket de auditoría donde Config entrega, el mismo de CloudTrail"
  type        = string
}

variable "kms_key_arn" {
  description = "Clave KMS que cifra lo que Config entrega"
  type        = string
}

variable "name_prefix" {
  description = "Prefijo para nombrar los recursos del módulo"
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9-]{3,32}$", var.name_prefix))
    error_message = "Usa de 3 a 32 caracteres: minúsculas, números o guiones."
  }
}

variable "state_bucket_name" {
  description = "Bucket del state de Terraform cuyos objetos se auditan con data events"
  type        = string
}

variable "log_retention_days" {
  description = "Días que se conservan los logs antes de borrarlos"
  type        = number
  default     = 365
}

variable "extra_data_event_buckets" {
  description = "Otros buckets cuyos objetos también se auditan con data events"
  type        = list(string)
  default     = []
}

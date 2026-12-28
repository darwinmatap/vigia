variable "name_prefix" {
  description = "Prefijo para nombrar los recursos del módulo"
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9-]{3,32}$", var.name_prefix))
    error_message = "Usa de 3 a 32 caracteres: minúsculas, números o guiones."
  }
}

variable "source_file" {
  description = "Ruta del archivo de código de la Lambda (app/upload/src/app.py)"
  type        = string
}

variable "bucket_name" {
  description = "Bucket de la bóveda donde se suben los documentos"
  type        = string
}

variable "bucket_arn" {
  description = "ARN del bucket de la bóveda"
  type        = string
}

variable "kms_key_arn" {
  description = "Clave de la bóveda: cifra los documentos y los logs de la Lambda"
  type        = string
}

variable "upload_prefix" {
  description = "Única ruta del bucket donde la Lambda puede autorizar subidas"
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9-]+/$", var.upload_prefix))
    error_message = "Usa minúsculas, números o guiones, terminado en /."
  }
}

variable "max_bytes" {
  description = "Tamaño máximo de un documento, en bytes"
  type        = number
  default     = 10485760

  validation {
    condition     = var.max_bytes >= 1 && var.max_bytes == floor(var.max_bytes)
    error_message = "Debe ser un entero positivo."
  }
}

variable "url_ttl_seconds" {
  description = "Segundos de validez de cada subida firmada"
  type        = number
  default     = 300

  validation {
    condition     = var.url_ttl_seconds >= 1 && var.url_ttl_seconds <= 300 && var.url_ttl_seconds == floor(var.url_ttl_seconds)
    error_message = "Debe ser un entero entre 1 y 300."
  }
}

variable "memory_size" {
  description = "Memoria de la Lambda en MB. Se ajusta con las líneas REPORT de los logs"
  type        = number
  default     = 128
}

variable "timeout" {
  description = "Segundos máximos por invocación"
  type        = number
  default     = 10
}

variable "log_retention_days" {
  description = "Días que se conservan los logs de la Lambda"
  type        = number
  default     = 365
}

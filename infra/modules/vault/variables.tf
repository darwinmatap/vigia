variable "name_prefix" {
  description = "Prefijo para nombrar los recursos del módulo"
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9-]{3,32}$", var.name_prefix))
    error_message = "Usa de 3 a 32 caracteres: minúsculas, números o guiones."
  }
}

variable "upload_prefix" {
  description = "Única ruta del bucket donde se permite escribir"
  type        = string
  default     = "uploads/"

  validation {
    condition     = can(regex("^[a-z0-9-]+/$", var.upload_prefix))
    error_message = "Usa minúsculas, números o guiones, terminado en /."
  }
}

variable "noncurrent_version_days" {
  description = "Días que se conserva una versión anterior de un documento antes de borrarla"
  type        = number
  default     = 30
}

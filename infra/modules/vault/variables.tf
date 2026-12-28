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

variable "writer_role_arns" {
  description = "Roles que, además de GuardDuty, pueden escribir en la bóveda. Vacío: solo GuardDuty"
  type        = list(string)
  default     = []

  validation {
    condition     = alltrue([for arn in var.writer_role_arns : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/", arn))])
    error_message = "Cada elemento debe ser el ARN de un rol de IAM."
  }
}

variable "extra_log_group_names" {
  description = "Log groups de otros módulos que la clave de la bóveda puede cifrar"
  type        = list(string)
  default     = []

  validation {
    condition     = alltrue([for name in var.extra_log_group_names : can(regex("^/[A-Za-z0-9_/.#-]+$", name))])
    error_message = "Cada elemento debe ser el nombre de un log group de CloudWatch, empezando con /."
  }
}

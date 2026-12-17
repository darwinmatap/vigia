variable "aws_region" {
  description = "Región única del proyecto."
  type        = string
  default     = "us-east-1"
}

variable "allowed_account_id" {
  description = "Única cuenta donde se permite aplicar este código (vigia-dev). Se pasa por variable de entorno, no se escribe en el repo."
  type        = string

  validation {
    condition     = can(regex("^[0-9]{12}$", var.allowed_account_id))
    error_message = "Debe ser un ID de cuenta AWS de 12 dígitos."
  }
}

variable "github_owner" {
  description = "Usuario u organización dueña del repositorio."
  type        = string
  default     = "darwinmatap"
}

variable "github_repo" {
  description = "Nombre del repositorio que podrá asumir los roles."
  type        = string
  default     = "vigia"
}

variable "github_owner_id" {
  description = "ID inmutable del dueño del repositorio en GitHub (parte del sub del token OIDC)."
  type        = string
  default     = "142550410"
}

variable "github_repo_id" {
  description = "ID inmutable del repositorio en GitHub (parte del sub del token OIDC)."
  type        = string
  default     = "1499815070"
}

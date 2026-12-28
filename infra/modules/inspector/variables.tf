variable "account_id" {
  description = "Cuenta donde se activa Inspector. Llega como variable: el módulo no tiene data sources"
  type        = string

  validation {
    condition     = can(regex("^[0-9]{12}$", var.account_id))
    error_message = "Debe ser un ID de cuenta AWS de 12 dígitos."
  }
}

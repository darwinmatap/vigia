# El nombre del bucket no se escribe aquí: se pasa al hacer init (configuración parcial).
# Así el mismo código sirve en tu PC y en el pipeline.
terraform {
  backend "s3" {
    key          = "bootstrap/terraform.tfstate"
    region       = "us-east-1"
    encrypt      = true
    use_lockfile = true
  }
}

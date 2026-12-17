# Mismo bucket que el bootstrap, otra key. El bucket se pasa al hacer init.
terraform {
  backend "s3" {
    key          = "envs/dev/terraform.tfstate"
    region       = "us-east-1"
    encrypt      = true
    use_lockfile = true
  }
}

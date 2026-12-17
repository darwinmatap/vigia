provider "aws" {
  region              = var.aws_region
  allowed_account_ids = [var.allowed_account_id]

  default_tags {
    tags = {
      Project     = "vigia"
      Environment = "dev"
      ManagedBy   = "terraform"
      Repository  = "darwinmatap/vigia"
    }
  }
}

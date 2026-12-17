provider "aws" {
  region              = var.aws_region
  allowed_account_ids = [var.allowed_account_id]

  default_tags {
    tags = {
      Project    = "vigia"
      Stack      = "bootstrap"
      ManagedBy  = "terraform"
      Repository = "${var.github_owner}/${var.github_repo}"
    }
  }
}

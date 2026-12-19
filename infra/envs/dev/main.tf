# Agrupa en la consola todos los recursos con el tag Project=vigia.
resource "aws_resourcegroups_group" "vigia" {
  name        = "vigia-dev"
  description = "Todos los recursos del proyecto Vigia en dev"

  resource_query {
    query = jsonencode({
      ResourceTypeFilters = ["AWS::AllSupported"]
      TagFilters = [
        {
          Key    = "Project"
          Values = ["vigia"]
        }
      ]
    })
  }
}

module "security_baseline" {
  source = "../../modules/security-baseline"

  name_prefix = "vigia"
}

module "cloudtrail" {
  source = "../../modules/cloudtrail"

  name_prefix       = "vigia"
  state_bucket_name = var.state_bucket_name
}

module "guardduty" {
  source = "../../modules/guardduty"
}

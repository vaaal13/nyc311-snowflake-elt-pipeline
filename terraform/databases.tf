locals {
  databases = {
    RAW            = "Bronze layer: source data landed as-is"
    ANALYTICS_DEV  = "Silver and gold models, development"
    ANALYTICS_PROD = "Silver and gold models, production"
  }
}

resource "snowflake_database" "this" {
  for_each = local.databases

  name    = each.key
  comment = each.value
}
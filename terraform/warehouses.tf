locals {
  warehouses = {
    LOADING_WH      = "Ingestion into RAW"
    TRANSFORMING_WH = "dbt transformations"
    REPORTING_WH    = "BI queries"
  }
}

resource "snowflake_warehouse" "this" {
  for_each = local.warehouses

  name                = each.key
  comment             = each.value
  warehouse_size      = "XSMALL"
  auto_suspend        = 60
  auto_resume         = "true"
  initially_suspended = true
}
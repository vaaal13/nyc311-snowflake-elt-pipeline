locals {
  raw_schemas = {
    NYC311  = "311 service requests from the NYC Open Data API"
    WEATHER = "Daily weather by borough from the Open-Meteo API"
  }
}

resource "snowflake_schema" "raw" {
  for_each = local.raw_schemas

  database = snowflake_database.this["RAW"].name
  name     = each.key
  comment  = each.value
}
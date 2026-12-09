resource "snowflake_schema" "raw_olist" {
  database = snowflake_database.this["RAW"].name
  name     = "OLIST"
  comment  = "Olist e-commerce source data"
}
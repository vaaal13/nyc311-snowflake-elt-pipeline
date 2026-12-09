locals {
  # Snowflake wants the key body only, without the BEGIN/END lines
  public_keys = {
    for name, path in {
      pipeline = var.pipeline_public_key_path
      powerbi  = var.powerbi_public_key_path
    } :
    name => join("", [
      for line in split("\n", trimspace(file(pathexpand(path)))) :
      line if !startswith(line, "-----")
    ])
  }
}

resource "snowflake_service_user" "pipeline" {
  provider = snowflake.security_admin

  name              = "PIPELINE_SVC"
  comment           = "Runs ingestion, dbt and Airflow jobs"
  default_role      = snowflake_account_role.this["TRANSFORMER"].name
  default_warehouse = snowflake_warehouse.this["TRANSFORMING_WH"].name
  rsa_public_key    = local.public_keys["pipeline"]
}

resource "snowflake_grant_account_role" "pipeline" {
  provider = snowflake.security_admin
  for_each = toset(["LOADER", "TRANSFORMER"])

  role_name = snowflake_account_role.this[each.key].name
  user_name = snowflake_service_user.pipeline.name
}

resource "snowflake_service_user" "powerbi" {
  provider = snowflake.security_admin

  name              = "POWERBI_SVC"
  comment           = "Read-only access for Power BI reports"
  default_role      = snowflake_account_role.this["REPORTER"].name
  default_warehouse = snowflake_warehouse.this["REPORTING_WH"].name
  rsa_public_key    = local.public_keys["powerbi"]
}

resource "snowflake_grant_account_role" "powerbi" {
  provider = snowflake.security_admin

  role_name = snowflake_account_role.this["REPORTER"].name
  user_name = snowflake_service_user.powerbi.name
}
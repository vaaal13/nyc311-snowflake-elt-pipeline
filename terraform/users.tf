locals {
  # Snowflake wants the key body only, without the BEGIN/END lines
  pipeline_public_key = join("", [
    for line in split("\n", trimspace(file(pathexpand(var.pipeline_public_key_path)))) :
    line if !startswith(line, "-----")
  ])
}

resource "snowflake_service_user" "pipeline" {
  provider = snowflake.security_admin

  name              = "PIPELINE_SVC"
  comment           = "Runs ingestion, dbt and Airflow jobs"
  default_role      = snowflake_account_role.this["TRANSFORMER"].name
  default_warehouse = snowflake_warehouse.this["TRANSFORMING_WH"].name
  rsa_public_key    = local.pipeline_public_key
}

resource "snowflake_grant_account_role" "pipeline" {
  provider = snowflake.security_admin
  for_each = toset(["LOADER", "TRANSFORMER"])

  role_name = snowflake_account_role.this[each.key].name
  user_name = snowflake_service_user.pipeline.name
}
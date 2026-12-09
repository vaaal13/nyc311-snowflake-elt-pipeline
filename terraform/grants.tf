# ---------- LOADER: writes into the RAW schemas ----------

resource "snowflake_grant_privileges_to_account_role" "loader_raw_db" {
  provider = snowflake.security_admin

  account_role_name = snowflake_account_role.this["LOADER"].name
  privileges        = ["USAGE"]

  on_account_object {
    object_type = "DATABASE"
    object_name = snowflake_database.this["RAW"].name
  }
}

resource "snowflake_grant_privileges_to_account_role" "loader_raw_schema" {
  provider = snowflake.security_admin
  for_each = local.raw_schemas

  account_role_name = snowflake_account_role.this["LOADER"].name
  privileges        = ["USAGE", "CREATE TABLE", "CREATE STAGE", "CREATE FILE FORMAT"]

  on_schema {
    schema_name = snowflake_schema.raw[each.key].fully_qualified_name
  }
}

# ---------- TRANSFORMER: reads RAW, builds in ANALYTICS ----------

resource "snowflake_grant_privileges_to_account_role" "transformer_raw_db" {
  provider = snowflake.security_admin

  account_role_name = snowflake_account_role.this["TRANSFORMER"].name
  privileges        = ["USAGE"]

  on_account_object {
    object_type = "DATABASE"
    object_name = snowflake_database.this["RAW"].name
  }
}

resource "snowflake_grant_privileges_to_account_role" "transformer_raw_schema" {
  provider = snowflake.security_admin
  for_each = local.raw_schemas

  account_role_name = snowflake_account_role.this["TRANSFORMER"].name
  privileges        = ["USAGE"]

  on_schema {
    schema_name = snowflake_schema.raw[each.key].fully_qualified_name
  }
}

# Tables the loader creates later become readable automatically
resource "snowflake_grant_privileges_to_account_role" "transformer_raw_future_tables" {
  provider = snowflake.security_admin
  for_each = local.raw_schemas

  account_role_name = snowflake_account_role.this["TRANSFORMER"].name
  privileges        = ["SELECT"]

  on_schema_object {
    future {
      object_type_plural = "TABLES"
      in_schema          = snowflake_schema.raw[each.key].fully_qualified_name
    }
  }
}

resource "snowflake_grant_privileges_to_account_role" "transformer_analytics_db" {
  provider = snowflake.security_admin
  for_each = toset(["ANALYTICS_DEV", "ANALYTICS_PROD"])

  account_role_name = snowflake_account_role.this["TRANSFORMER"].name
  privileges        = ["USAGE", "CREATE SCHEMA"]

  on_account_object {
    object_type = "DATABASE"
    object_name = snowflake_database.this[each.key].name
  }
}

# ---------- REPORTER: read-only entry into production ----------

resource "snowflake_grant_privileges_to_account_role" "reporter_prod_db" {
  provider = snowflake.security_admin

  account_role_name = snowflake_account_role.this["REPORTER"].name
  privileges        = ["USAGE"]

  on_account_object {
    object_type = "DATABASE"
    object_name = snowflake_database.this["ANALYTICS_PROD"].name
  }
}

resource "snowflake_grant_privileges_to_account_role" "reporter_prod_future_schemas" {
  provider = snowflake.security_admin

  account_role_name = snowflake_account_role.this["REPORTER"].name
  privileges        = ["USAGE"]

  on_schema {
    future_schemas_in_database = snowflake_database.this["ANALYTICS_PROD"].name
  }
}
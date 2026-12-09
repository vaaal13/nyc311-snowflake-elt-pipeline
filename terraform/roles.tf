locals {
  # role => warehouse it is allowed to use
  roles = {
    LOADER      = "LOADING_WH"
    TRANSFORMER = "TRANSFORMING_WH"
    REPORTER    = "REPORTING_WH"
  }
}

resource "snowflake_account_role" "this" {
  provider = snowflake.security_admin
  for_each = local.roles

  name    = each.key
  comment = "Functional role using ${each.value}"
}

# Roll custom roles up to SYSADMIN so admins can see everything they own
resource "snowflake_grant_account_role" "to_sysadmin" {
  provider = snowflake.security_admin
  for_each = local.roles

  role_name        = snowflake_account_role.this[each.key].name
  parent_role_name = "SYSADMIN"
}

resource "snowflake_grant_privileges_to_account_role" "warehouse_usage" {
  provider = snowflake.security_admin
  for_each = local.roles

  account_role_name = snowflake_account_role.this[each.key].name
  privileges        = ["USAGE"]

  on_account_object {
    object_type = "WAREHOUSE"
    object_name = snowflake_warehouse.this[each.value].name
  }
}
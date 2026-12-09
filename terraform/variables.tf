variable "snowflake_organization" {
  description = "Snowflake organization name"
  type        = string
}

variable "snowflake_account" {
  description = "Snowflake account name"
  type        = string
}

variable "snowflake_user" {
  description = "Service user Terraform logs in as"
  type        = string
  default     = "TERRAFORM_SVC"
}

variable "snowflake_private_key_path" {
  description = "Path to the service user's private key file"
  type        = string
  default     = "~/.snowflake-keys/tf_key.p8"
}

variable "pipeline_public_key_path" {
  description = "Path to the pipeline service user's public key file"
  type        = string
  default     = "~/.snowflake-keys/pipeline_key.pub"
}

variable "powerbi_public_key_path" {
  description = "Path to the Power BI service user's public key file"
  type        = string
  default     = "~/.snowflake-keys/powerbi_key.pub"
}
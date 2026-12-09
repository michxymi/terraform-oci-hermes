# Provider authentication is resolved through the standard OCI Terraform provider
# chain (for example, ~/.oci/config, OCI_CLI_PROFILE, or TF_VAR_/OCI_* environment
# variables). Never hardcode API keys or credentials in Terraform files.
provider "oci" {
  region = var.region
}

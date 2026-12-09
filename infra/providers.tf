# No credentials in code.
# - Pipeline: OIDC via ARM_USE_OIDC, ARM_CLIENT_ID, ARM_TENANT_ID, ARM_SUBSCRIPTION_ID
# - Laptop:   Azure CLI login (az login) plus ARM_SUBSCRIPTION_ID
provider "azurerm" {
  features {}

  # The bootstrap script registers the resource providers this demo needs,
  # so Terraform does not try to register dozens of them on every run.
  resource_provider_registrations = "none"
}

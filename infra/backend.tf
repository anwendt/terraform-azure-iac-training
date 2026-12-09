# Remote state in Azure Storage, with locking via blob leases.
# The concrete values live in backend.hcl, written by bootstrap/bootstrap.sh:
#   terraform init -backend-config=backend.hcl
terraform {
  backend "azurerm" {}
}

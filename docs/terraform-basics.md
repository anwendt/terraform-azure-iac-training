# Terraform basics: cheat sheet

A one-page reference for participants of the training.

## The workflow

| Command | What it does | Changes anything? |
|---|---|---|
| `terraform init` | downloads providers and modules, connects the backend | no |
| `terraform fmt` | formats the code | only files |
| `terraform validate` | checks syntax and references | no |
| `terraform plan` | compares code, state and reality; shows what would change | no |
| `terraform apply` | carries out the changes and updates the state | **yes** |
| `terraform destroy` | deletes everything this configuration manages | **yes** |
| `terraform output` | shows output values | no |
| `terraform state list` | lists the resources in the state | no |

## Reading a plan

| Symbol | Meaning |
|---|---|
| `+` | create |
| `~` | update in place |
| `-` | destroy |
| `-/+` | destroy and re-create (replacement): **read carefully** |
| `<=` | read a data source |

The last line is the one that matters: `Plan: 1 to add, 0 to change, 0 to destroy.`

## HCL building blocks

```hcl
terraform {                      # settings: versions, providers, backend
  required_providers {
    azurerm = { source = "hashicorp/azurerm", version = "~> 4.0" }
  }
}

provider "azurerm" {             # how to talk to an API
  features {}
}

variable "location" {            # input
  type    = string
  default = "westeurope"
}

locals {                         # named expressions
  tags = { managed_by = "terraform" }
}

resource "azurerm_resource_group" "demo" {   # something Terraform manages
  name     = "rg-demo"
  location = var.location
  tags     = local.tags
}

data "azurerm_client_config" "current" {}    # read something that exists

output "rg_id" {                 # result
  value = azurerm_resource_group.demo.id
}
```

References use `type.name.attribute`, for example `azurerm_resource_group.demo.name`. Terraform derives the order of operations from these references.

## State

- Terraform's memory: which real object belongs to which resource in the code.
- Store it remotely (here: Azure Storage), with locking. Never commit it to Git, never edit it by hand.
- Useful commands: `terraform state list`, `terraform state show <address>`, `terraform import`, `terraform state mv`.

## Files in this repository

| File | Content |
|---|---|
| `versions.tf` | Terraform and provider versions |
| `providers.tf` | provider configuration |
| `backend.tf` + `backend.hcl` | where the state lives |
| `variables.tf` | inputs with types, defaults and validation |
| `terraform.tfvars` | the values for this environment |
| `main.tf` | the resources |
| `outputs.tf` | results |
| `.terraform.lock.hcl` | exact provider versions and checksums (commit it) |

## Try it yourself

1. Install Terraform: <https://developer.hashicorp.com/terraform/install>
2. Clone this repository, log in with `az login`, and follow [setup.md](setup.md) in your own subscription.
3. Change something, run `terraform plan`, and read the result before you apply.

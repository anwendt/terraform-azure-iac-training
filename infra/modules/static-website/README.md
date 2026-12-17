# Module: static-website

Deploys one static website on Azure Storage: a storage account with static website hosting and a rendered `index.html`.

## Usage

```hcl
module "website" {
  source = "./modules/static-website"

  name_prefix         = "iacdemo"
  short_name          = "web"
  resource_group_name = azurerm_resource_group.demo.name
  location            = "westeurope"
  environment         = "demo"
  message             = "Hello from Terraform!"
  tags                = { owner = "anwendt" }
}
```

Several websites with `for_each`:

```hcl
module "website" {
  source   = "./modules/static-website"
  for_each = var.websites

  short_name = each.key
  message    = each.value.message
  # ...
}
```

## Inputs

| Name | Type | Default | Description |
|---|---|---|---|
| `name_prefix` | string | | Prefix for the storage account name |
| `short_name` | string | | 2 to 6 lowercase letters or digits, part of the storage account name |
| `resource_group_name` | string | | Existing resource group |
| `location` | string | | Azure region |
| `environment` | string | | Environment name shown on the page |
| `message` | string | | Headline shown on the page |
| `replication_type` | string | `LRS` | `LRS`, `ZRS` or `GRS` |
| `tags` | map(string) | `{}` | Tags for all resources |

## Outputs

| Name | Description |
|---|---|
| `url` | Public URL of the website |
| `storage_account_name` | Name of the storage account |

## Design notes

- The module declares its providers in `versions.tf` but does not configure them. Credentials and provider settings stay in the root module.
- The storage account name is `st<name_prefix><short_name><random suffix>`, at most 22 characters with an 8-character prefix.
- The resource group is an input, not created by the module, so several websites can share one group.

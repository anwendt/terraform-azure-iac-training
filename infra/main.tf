# Demo infrastructure: one resource group and one or more static websites.
# Each website comes from the module in modules/static-website.

locals {
  tags = merge(
    {
      purpose     = "iac-training"
      environment = var.environment
      managed_by  = "terraform"
    },
    var.tags,
  )
}

resource "azurerm_resource_group" "demo" {
  name     = "rg-${var.prefix}-${var.environment}"
  location = var.location
  tags     = local.tags
}

# for_each over a map: every key becomes one module instance with a stable
# address, e.g. module.website["web"]. Adding or removing a key only touches
# that one website, unlike count, where the index of every later item shifts.
module "website" {
  source   = "./modules/static-website"
  for_each = var.websites

  name_prefix         = var.prefix
  short_name          = each.key
  resource_group_name = azurerm_resource_group.demo.name
  location            = azurerm_resource_group.demo.location
  environment         = var.environment
  message             = each.value.message
  replication_type    = each.value.replication_type
  tags                = local.tags
}

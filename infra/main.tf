# Demo infrastructure: a resource group and a storage account that hosts a
# static website. Cheap, created in about a minute, visible in a browser.

# Storage account names must be globally unique, so we add a random suffix.
# The suffix is stored in the state and stays stable between runs.
resource "random_string" "suffix" {
  length  = 6
  upper   = false
  special = false
}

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

resource "azurerm_storage_account" "web" {
  name                = "st${var.prefix}web${random_string.suffix.result}"
  resource_group_name = azurerm_resource_group.demo.name
  location            = azurerm_resource_group.demo.location

  account_kind             = "StorageV2"
  account_tier             = "Standard"
  account_replication_type = var.replication_type

  # Secure defaults: HTTPS only, modern TLS, no anonymous blob containers.
  # The static website endpoint is still public, which is what we want here.
  https_traffic_only_enabled      = true
  min_tls_version                 = "TLS1_2"
  allow_nested_items_to_be_public = false

  tags = local.tags
}

# Turns on static website hosting and creates the special $web container.
resource "azurerm_storage_account_static_website" "web" {
  storage_account_id = azurerm_storage_account.web.id
  index_document     = "index.html"
  error_404_document = "index.html"
}

# The page itself, rendered from a template with values from variables.
resource "azurerm_storage_blob" "index" {
  name                   = "index.html"
  storage_account_name   = azurerm_storage_account.web.name
  storage_container_name = "$web"
  type                   = "Block"
  content_type           = "text/html; charset=utf-8"

  source_content = templatefile("${path.module}/templates/index.html.tftpl", {
    message        = var.message
    environment    = var.environment
    resource_group = azurerm_resource_group.demo.name
    location       = var.location
  })

  # The $web container only exists once static website hosting is enabled.
  depends_on = [azurerm_storage_account_static_website.web]
}

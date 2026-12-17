output "url" {
  description = "Public URL of the website."
  value       = azurerm_storage_account.this.primary_web_endpoint
}

output "storage_account_name" {
  description = "Name of the storage account that hosts the website."
  value       = azurerm_storage_account.this.name
}

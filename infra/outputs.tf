output "website_url" {
  description = "Public URL of the demo website."
  value       = azurerm_storage_account.web.primary_web_endpoint
}

output "resource_group_name" {
  description = "Resource group that holds the demo resources."
  value       = azurerm_resource_group.demo.name
}

output "storage_account_name" {
  description = "Storage account that hosts the website."
  value       = azurerm_storage_account.web.name
}

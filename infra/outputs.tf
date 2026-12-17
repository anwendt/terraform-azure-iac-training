output "website_urls" {
  description = "Public URL of every website, by key."
  value       = { for name, site in module.website : name => site.url }
}

output "storage_account_names" {
  description = "Storage account of every website, by key."
  value       = { for name, site in module.website : name => site.storage_account_name }
}

output "resource_group_name" {
  description = "Resource group that holds the demo resources."
  value       = azurerm_resource_group.demo.name
}

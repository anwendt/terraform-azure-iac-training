# Refactoring without rebuilding.
#
# The website resources used to live directly in the root module. They now live
# in module.website["web"]. Without these blocks, Terraform would see four
# resources to destroy and four new ones to create, and the website would get
# a new storage account and URL. With them, the plan only says "has moved to"
# and shows: Plan: 0 to add, 0 to change, 0 to destroy.
#
# Keep moved blocks until every state that used the old addresses has been
# applied; then they can be removed.

moved {
  from = random_string.suffix
  to   = module.website["web"].random_string.suffix
}

moved {
  from = azurerm_storage_account.web
  to   = module.website["web"].azurerm_storage_account.this
}

moved {
  from = azurerm_storage_account_static_website.web
  to   = module.website["web"].azurerm_storage_account_static_website.this
}

moved {
  from = azurerm_storage_blob.index
  to   = module.website["web"].azurerm_storage_blob.index
}

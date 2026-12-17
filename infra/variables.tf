variable "prefix" {
  description = "Short prefix for all resource names. Lowercase letters and digits, 3 to 8 characters."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9]{3,8}$", var.prefix))
    error_message = "prefix must be 3 to 8 lowercase letters or digits (storage account naming rules)."
  }
}

variable "environment" {
  description = "Environment name, used in resource names, tags and on the web pages."
  type        = string
  default     = "demo"

  validation {
    condition     = can(regex("^[a-z0-9]{2,10}$", var.environment))
    error_message = "environment must be 2 to 10 lowercase letters or digits."
  }
}

variable "location" {
  description = "Azure region for all resources."
  type        = string
  default     = "westeurope"
}

variable "websites" {
  description = <<-EOT
    Websites to deploy, keyed by a short name (2 to 6 lowercase letters or digits).
    The key becomes part of the storage account name and of the module address,
    e.g. module.website["web"]. Changing a key means a new website.
  EOT
  type = map(object({
    message          = string
    replication_type = optional(string, "LRS")
  }))

  validation {
    condition     = length(var.websites) > 0
    error_message = "Define at least one website."
  }

  validation {
    condition     = alltrue([for name in keys(var.websites) : can(regex("^[a-z0-9]{2,6}$", name))])
    error_message = "Website keys must be 2 to 6 lowercase letters or digits."
  }

  validation {
    condition     = alltrue([for site in values(var.websites) : length(site.message) > 0 && length(site.message) <= 120])
    error_message = "Each message must be between 1 and 120 characters."
  }
}

variable "tags" {
  description = "Extra tags merged into the default tags."
  type        = map(string)
  default     = {}
}

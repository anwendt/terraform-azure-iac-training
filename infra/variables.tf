variable "prefix" {
  description = "Short prefix for all resource names. Lowercase letters and digits, 3 to 8 characters."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9]{3,8}$", var.prefix))
    error_message = "prefix must be 3 to 8 lowercase letters or digits (storage account naming rules)."
  }
}

variable "environment" {
  description = "Environment name, used in resource names, tags and on the web page."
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

variable "message" {
  description = "Headline shown on the demo website. Changing it is the live change in the demo."
  type        = string
  default     = "Hello from Terraform!"

  validation {
    condition     = length(var.message) > 0 && length(var.message) <= 120
    error_message = "message must be between 1 and 120 characters."
  }
}

variable "replication_type" {
  description = "Storage replication. Changing it shows how Terraform handles an in-place update vs. a replacement."
  type        = string
  default     = "LRS"

  validation {
    condition     = contains(["LRS", "ZRS", "GRS"], var.replication_type)
    error_message = "replication_type must be one of LRS, ZRS or GRS."
  }
}

variable "tags" {
  description = "Extra tags merged into the default tags."
  type        = map(string)
  default     = {}
}

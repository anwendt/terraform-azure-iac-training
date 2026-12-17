variable "name_prefix" {
  description = "Prefix for the storage account name, e.g. the project prefix."
  type        = string
}

variable "short_name" {
  description = "Short name of this website, part of the storage account name. 2 to 6 lowercase letters or digits."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9]{2,6}$", var.short_name))
    error_message = "short_name must be 2 to 6 lowercase letters or digits."
  }
}

variable "resource_group_name" {
  description = "Existing resource group to deploy into."
  type        = string
}

variable "location" {
  description = "Azure region."
  type        = string
}

variable "environment" {
  description = "Environment name shown on the page."
  type        = string
}

variable "message" {
  description = "Headline shown on the page."
  type        = string
}

variable "replication_type" {
  description = "Storage replication: LRS, ZRS or GRS."
  type        = string
  default     = "LRS"

  validation {
    condition     = contains(["LRS", "ZRS", "GRS"], var.replication_type)
    error_message = "replication_type must be one of LRS, ZRS or GRS."
  }
}

variable "tags" {
  description = "Tags for all resources in this module."
  type        = map(string)
  default     = {}
}

terraform {
  required_version = "~> 1.17.0"

  required_providers {
    cloudflare = {
      source  = "cloudflare/cloudflare"
      version = "5.30.0" # Exact pin; the lock file holds its checksums
    }
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "5.15.0" # Same build as before HashiCorp's December 2026 incident (checksums compared)
    }
  }

  backend "azurerm" {
    resource_group_name  = "rg-tfstate-tf"
    storage_account_name = "sttfstateajwtf"
    container_name       = "tfstate"
    key                  = "secure-tls-app.tfstate"
    use_azuread_auth     = true
  }
}

# Reads CLOUDFLARE_API_TOKEN from the environment, so no token in code.
provider "cloudflare" {}

provider "azurerm" {
  features {}
  subscription_id     = var.subscription_id
  storage_use_azuread = true
}

variable "subscription_id" {
  type = string
}

variable "cloudflare_zone_id" {
  type = string
}

# Off by default: Azure can only issue and renew the managed certificate while the CNAME is DNS only.
variable "cname_proxied" {
  type    = bool
  default = false
}

# Off by default: the PostgreSQL server bills by the hour.
variable "database_enabled" {
  type    = bool
  default = false
}

# My Entra user, made a database administrator. Kept out of the repo, set in the variable group.
variable "my_object_id" {
  type = string
}

variable "my_upn" {
  type = string
}

# The full image reference, ending in its digest. The pipeline works it out, so it isn't in the variable group.
variable "app_image" {
  type = string

  validation {
    condition     = length(var.app_image) > 0 && !startswith(var.app_image, "$(")
    error_message = "app_image is empty or still a pipeline placeholder."
  }
}
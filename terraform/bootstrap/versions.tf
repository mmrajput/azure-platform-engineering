terraform {
  required_version = ">= 1.17"

  required_providers {
    # Pins match terraform/modules/versions.tf. A provider bump is its own PR.
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 5.0"
    }
    azuread = {
      source  = "hashicorp/azuread"
      version = "~> 3.0"
    }
    null = {
      source  = "hashicorp/null"
      version = "~> 3.0"
    }
  }
}

provider "azurerm" {
  features {}
  subscription_id     = var.subscription_id
  storage_use_azuread = true

  # azurerm v5 registers no resource providers by default. "legacy" keeps the
  # v4 behavior so this bootstrap still works on a fresh subscription.
  resource_provider_registrations = "legacy"
}

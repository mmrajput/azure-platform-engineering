terraform {
  required_version = ">= 1.17"

  required_providers {
    # Pin chosen at phase 1a. A provider bump is its own PR: edit the pin,
    # re-run every module's terraform test, then tag the moved module versions.
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.20"
    }
    azuread = {
      source  = "hashicorp/azuread"
      version = "~> 3.0"
    }
    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = "~> 2.30"
    }
    helm = {
      source  = "hashicorp/helm"
      version = "~> 2.14"
    }
  }
}

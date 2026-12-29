terraform {
  backend "azurerm" {
    resource_group_name  = "rg-shared-tfstate"
    storage_account_name = "sttfstatep6k1gb"
    container_name       = "tfstate-global"
    key                  = "bootstrap/terraform.tfstate"
    # Shared-key access is disabled on the account; Entra ID is the only
    # authentication path (see main.tf shared_access_key_enabled = false).
    use_azuread_auth = true
  }
}

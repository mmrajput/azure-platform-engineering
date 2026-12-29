output "resource_group_name" {
  description = "Name of the resource group holding the state storage account."
  value       = azurerm_resource_group.tfstate.name
}

output "storage_account_name" {
  description = "Name of the state storage account. Set as ARM_STATE_ACCOUNT_HUB / _DEV / _PROD in the environment."
  value       = azurerm_storage_account.tfstate.name
}

output "container_names" {
  description = "Map of environment to container name."
  value = {
    hub  = azurerm_storage_container.tfstate["tfstate-hub"].name
    dev  = azurerm_storage_container.tfstate["tfstate-dev"].name
    prod = azurerm_storage_container.tfstate["tfstate-prod"].name
    # _global stacks and bootstrap itself; engineer only.
    global = azurerm_storage_container.tfstate["tfstate-global"].name
  }
}

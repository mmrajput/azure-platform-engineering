# Plan-only tests for terraform/bootstrap.
# Run with: terraform test
# No real Azure resources are created; the mock provider intercepts all calls.

mock_provider "azurerm" {}
mock_provider "null" {}

variables {
  subscription_id    = "00000000-0000-0000-0000-000000000000"
  location           = "swedencentral"
  engineer_object_id = "11111111-1111-1111-1111-111111111111"
}

# ── Storage account security settings ────────────────────────────────────────

run "shared_key_access_is_disabled" {
  command = plan

  assert {
    condition     = azurerm_storage_account.tfstate.shared_access_key_enabled == false
    error_message = "Shared key access must be disabled; Entra ID is the only authentication path."
  }
}

run "blob_versioning_is_enabled" {
  command = plan

  assert {
    condition     = azurerm_storage_account.tfstate.blob_properties[0].versioning_enabled == true
    error_message = "Blob versioning must be enabled so state file history is retained."
  }
}

run "soft_delete_is_30_days" {
  command = plan

  assert {
    condition     = azurerm_storage_account.tfstate.blob_properties[0].delete_retention_policy[0].days == 30
    error_message = "Soft delete retention must be 30 days."
  }
}

run "container_soft_delete_is_30_days" {
  command = plan

  assert {
    condition     = azurerm_storage_account.tfstate.blob_properties[0].container_delete_retention_policy[0].days == 30
    error_message = "Container soft delete must be 30 days so a deleted state container is recoverable."
  }
}

run "tls_version_is_1_2" {
  command = plan

  assert {
    condition     = azurerm_storage_account.tfstate.min_tls_version == "TLS1_2"
    error_message = "Minimum TLS version must be TLS1_2."
  }
}

# ── Delete lock ───────────────────────────────────────────────────────────────

run "delete_lock_is_cannot_delete" {
  command = plan

  assert {
    condition     = azurerm_management_lock.tfstate.lock_level == "CanNotDelete"
    error_message = "Management lock must be CanNotDelete to protect the state account."
  }
}

# ── Containers ────────────────────────────────────────────────────────────────

run "four_containers_are_created" {
  command = plan

  assert {
    condition     = length(azurerm_storage_container.tfstate) == 4
    error_message = "Exactly four state containers must be created (hub, dev, prod, global)."
  }

  assert {
    condition     = contains(keys(azurerm_storage_container.tfstate), "tfstate-global")
    error_message = "The tfstate-global container must exist (ADR 0019)."
  }
}

run "containers_are_private" {
  command = plan

  assert {
    condition     = alltrue([for c in azurerm_storage_container.tfstate : c.container_access_type == "private"])
    error_message = "All state containers must have private access."
  }
}

# ── Engineer RBAC ─────────────────────────────────────────────────────────────

run "engineer_has_contributor_on_hub" {
  command = plan

  assert {
    condition     = azurerm_role_assignment.engineer_hub.role_definition_name == "Storage Blob Data Contributor"
    error_message = "Engineer must have Storage Blob Data Contributor on the hub container."
  }
}

run "engineer_has_contributor_on_dev" {
  command = plan

  assert {
    condition     = azurerm_role_assignment.engineer_dev.role_definition_name == "Storage Blob Data Contributor"
    error_message = "Engineer must have Storage Blob Data Contributor on the dev container."
  }
}

run "engineer_has_contributor_on_prod" {
  command = plan

  assert {
    condition     = azurerm_role_assignment.engineer_prod.role_definition_name == "Storage Blob Data Contributor"
    error_message = "Engineer must have Storage Blob Data Contributor on the prod container."
  }
}

run "engineer_has_contributor_on_global" {
  command = plan

  assert {
    condition     = azurerm_role_assignment.engineer_global.role_definition_name == "Storage Blob Data Contributor"
    error_message = "Engineer must have Storage Blob Data Contributor on the global container."
  }

  assert {
    condition     = azurerm_role_assignment.engineer_global.principal_id == var.engineer_object_id
    error_message = "Only the engineer may hold a role on the global container (ADR 0019)."
  }
}

# ── Tagging ───────────────────────────────────────────────────────────────────

run "required_tags_are_present" {
  command = plan

  assert {
    condition = alltrue([
      contains(keys(azurerm_storage_account.tfstate.tags), "env"),
      contains(keys(azurerm_storage_account.tfstate.tags), "edition"),
      contains(keys(azurerm_storage_account.tfstate.tags), "owner"),
      contains(keys(azurerm_storage_account.tfstate.tags), "cost-center"),
    ])
    error_message = "Storage account must carry env, edition, owner and cost-center tags."
  }
}

run "edition_tag_is_base" {
  command = plan

  assert {
    condition     = azurerm_storage_account.tfstate.tags["edition"] == "base"
    error_message = "edition tag must be 'base'."
  }
}

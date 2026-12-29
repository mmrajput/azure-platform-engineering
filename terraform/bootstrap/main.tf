locals {
  tags = {
    env         = "shared"
    edition     = "base"
    owner       = "platform"
    cost-center = "platform"
  }
}

# ── Resource group ────────────────────────────────────────────────────────────

resource "azurerm_resource_group" "tfstate" {
  name     = "rg-shared-tfstate"
  location = var.location
  tags     = local.tags

  lifecycle {
    prevent_destroy = true
  }
}

# ── Storage account ───────────────────────────────────────────────────────────

resource "azurerm_storage_account" "tfstate" {
  #checkov:skip=CKV2_AZURE_33:State account requires public endpoint access from GitHub-hosted runners and the engineer's machine; a private endpoint is not feasible before the VNet exists. Policy exemption documented in bootstrap.md § B8.
  #checkov:skip=CKV_AZURE_59:public_network_access_enabled cannot be false; GitHub-hosted runners reach the state account over the public endpoint before the hub VNet exists. Policy exemption documented in bootstrap.md § B8.
  #checkov:skip=CKV_AZURE_206:Base Edition uses LRS by design; GRS is an Enterprise Edition control documented in 13-storage-backup-dr.md.
  #checkov:skip=CKV2_AZURE_1:Platform-managed keys are used in Base Edition; CMK is an Enterprise Edition control per ADR 0001.
  #checkov:skip=CKV_AZURE_33:This account has no queue service; the queue logging rule does not apply.

  name                = "sttfstatep6k1gb"
  resource_group_name = azurerm_resource_group.tfstate.name
  location            = azurerm_resource_group.tfstate.location

  account_tier             = "Standard"
  account_replication_type = "LRS"
  account_kind             = "StorageV2"

  # Entra ID is the only authentication path; shared keys are disabled so that
  # a leaked SAS token cannot access state files.
  shared_access_key_enabled       = false
  default_to_oauth_authentication = true
  allow_nested_items_to_be_public = false

  min_tls_version            = "TLS1_2"
  https_traffic_only_enabled = true

  blob_properties {
    versioning_enabled = true

    # 30-day soft delete so an accidental state-file deletion is recoverable.
    delete_retention_policy {
      days = 30
    }

    # The CanNotDelete lock protects the account, not a data-plane container
    # delete. Without this, deleting a container such as tfstate-dev would be
    # unrecoverable. The setting is account-wide, so it covers every container.
    container_delete_retention_policy {
      days = 30
    }
  }

  tags = local.tags

  lifecycle {
    prevent_destroy = true
  }
}

# ── Delete lock ───────────────────────────────────────────────────────────────

resource "azurerm_management_lock" "tfstate" {
  name       = "lock-tfstate-delete"
  scope      = azurerm_storage_account.tfstate.id
  lock_level = "CanNotDelete"
  notes      = "State storage account must not be deleted. See docs/architecture/bootstrap.md for the recovery order if this lock must be lifted."
}

# ── State containers ──────────────────────────────────────────────────────────

resource "azurerm_storage_container" "tfstate" {
  #checkov:skip=CKV2_AZURE_21:Blob diagnostic logging is configured via Azure Monitor diagnostic settings in _global/monitoring, not at bootstrap time.

  # tfstate-global holds the state of the _global stacks and of bootstrap itself.
  # Only the engineer gets a role on it (ADR 0019): that state decides who may deploy.
  for_each = toset(["tfstate-hub", "tfstate-dev", "tfstate-prod", "tfstate-global"])

  name                  = each.key
  storage_account_id    = azurerm_storage_account.tfstate.id
  container_access_type = "private"
}

# ── Engineer RBAC ─────────────────────────────────────────────────────────────
# CI identity roles are deferred to AB#1b (the OIDC identities do not exist
# until _global/foundation is applied). The engineer needs write access now
# so that the initial _global/* applies can store their state.

resource "azurerm_role_assignment" "engineer_hub" {
  scope                = azurerm_storage_container.tfstate["tfstate-hub"].resource_manager_id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = var.engineer_object_id
}

resource "azurerm_role_assignment" "engineer_dev" {
  scope                = azurerm_storage_container.tfstate["tfstate-dev"].resource_manager_id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = var.engineer_object_id
}

resource "azurerm_role_assignment" "engineer_prod" {
  scope                = azurerm_storage_container.tfstate["tfstate-prod"].resource_manager_id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = var.engineer_object_id
}

# Engineer only. CI identities get no role on this container, ever (ADR 0019).
resource "azurerm_role_assignment" "engineer_global" {
  scope                = azurerm_storage_container.tfstate["tfstate-global"].resource_manager_id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = var.engineer_object_id
}

# ── EncryptionAtHost feature registration ─────────────────────────────────────
# Required before any AKS node pool with enable_host_encryption = true can be
# created (phase 3). Registration takes 15–30 minutes and is a no-op if already
# registered. See ADR 0015 and docs/architecture/bootstrap.md § B4.
# null_resource is intentional: azurerm v4 has no subscription-feature resource
# and the bootstrap already requires az login, so local-exec is consistent.

resource "null_resource" "encryption_at_host" {
  triggers = {
    # Re-runs only if the subscription changes — registration is permanent.
    subscription_id = var.subscription_id
  }

  provisioner "local-exec" {
    command = <<-EOT
      az feature register \
        --namespace Microsoft.Compute \
        --name EncryptionAtHost \
        --subscription ${var.subscription_id}
      az provider register \
        --namespace Microsoft.Compute \
        --subscription ${var.subscription_id}
    EOT
  }
}

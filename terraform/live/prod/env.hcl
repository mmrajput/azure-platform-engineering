# terraform/live/prod/env.hcl
# Same stacks as dev, upgraded Base Edition settings.
locals {
  env      = "prod"
  edition  = "base"
  location = "swedencentral" # ADR 0016

  prevent_destroy = false

  # A missing variable fails at once: there are no defaults, and no value is committed.
  subscription_id = get_env("ARM_SUBSCRIPTION_ID_PROD")
  state_account   = get_env("ARM_STATE_ACCOUNT_PROD")
  state_container = "tfstate-prod"

  # Starts empty; each stack story adds its own entry (see 06-deployment-control.md).
  stacks = []

  settings = {
    aks = {
      zones         = [1, 2, 3]
      sku_tier      = "Standard"
      outbound_type = "userAssignedNATGateway"
    }
    # ADR 0021: General Purpose with zone-redundant HA and geo-redundant backup.
    postgres = {
      sku            = "GP_Standard_D2ds_v5"
      ha_mode        = "ZoneRedundant"
      geo_backup     = true
      retention_days = 35
    }
    # ADR 0022: ZRS in Base Edition, RA-GZRS in Enterprise Edition.
    blob = {
      prod_media_redundancy = "ZRS"
    }
    network = {
      firewall_private_ip     = null
      ddos_protection_plan_id = null
    }
  }
}

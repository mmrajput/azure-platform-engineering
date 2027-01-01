# terraform/live/dev/env.hcl
locals {
  env      = "dev"
  edition  = "base"
  location = "swedencentral" # ADR 0016

  prevent_destroy = false

  # A missing variable fails at once: there are no defaults, and no value is committed.
  subscription_id = get_env("ARM_SUBSCRIPTION_ID_DEV")
  state_account   = get_env("ARM_STATE_ACCOUNT_DEV")
  state_container = "tfstate-dev"

  # Which stacks are deployed. A stack not listed here is not planned or applied,
  # even if its folder exists. Starts empty; each stack story adds its own entry.
  stacks = []

  settings = {
    aks = {
      zones         = [1]
      sku_tier      = "Free"
      outbound_type = "userAssignedNATGateway"
    }
    postgres = {
      sku            = "B_Standard_B1ms"
      ha_mode        = null
      geo_backup     = false
      retention_days = 7
    }
    blob = {
      prod_media_redundancy = "LRS"
    }
    network = {
      firewall_private_ip     = null
      ddos_protection_plan_id = null
    }
  }
}

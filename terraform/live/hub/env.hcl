# terraform/live/hub/env.hcl
locals {
  env      = "hub"
  edition  = "base"
  location = "swedencentral" # ADR 0016; customer deployments default to West Europe, ADR 0013

  prevent_destroy = false

  # In Base Edition all ARM_SUBSCRIPTION_ID_* hold the same ID. A missing variable
  # fails at once: there are no defaults, and no value is committed.
  subscription_id = get_env("ARM_SUBSCRIPTION_ID_HUB")
  state_account   = get_env("ARM_STATE_ACCOUNT_HUB")
  state_container = "tfstate-hub"

  # Starts empty; each stack story adds its own entry (see 06-deployment-control.md).
  stacks = []

  settings = {
    aks = {
      zones         = [1]
      sku_tier      = "Free"
      outbound_type = "userAssignedNATGateway"
    }
    network = {
      firewall_private_ip     = null
      ddos_protection_plan_id = null
    }
  }
}

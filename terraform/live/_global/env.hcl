# terraform/live/_global/env.hcl
# The persistent layer: foundation, governance, monitoring, github.
locals {
  env      = "_global"
  edition  = "base"
  location = "swedencentral" # ADR 0016

  # The persistent layer is never destroyed by a run --all destroy.
  prevent_destroy = true

  # A missing variable fails at once: there are no defaults, and no value is committed.
  subscription_id = get_env("ARM_SUBSCRIPTION_ID_GLOBAL")
  state_account   = get_env("ARM_STATE_ACCOUNT_GLOBAL")
  state_container = "tfstate-global" # fixed value, see ADR 0019

  # Starts empty; each stack story adds its own entry (see 06-deployment-control.md).
  stacks = []

  settings = {}
}

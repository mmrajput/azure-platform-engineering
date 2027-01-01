# terraform/live/root.hcl
# Written once. Every stack includes it, so backend and provider config
# cannot drift between stacks. See docs/architecture/05-iac-terragrunt.md.

locals {
  env = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals

  # In an included file, get_terragrunt_dir() is the including stack's folder,
  # so "unit" is e.g. "aks" for terraform/live/dev/aks.
  unit = basename(get_terragrunt_dir())

  # True only if this stack is listed for this environment in env.hcl.stacks.
  # Every stack's exclude block reads this value.
  enabled = contains(local.env.stacks, local.unit)
}

# Set once here from the flag in env.hcl: true for _global, false for hub, dev
# and prod. A missing flag in env.hcl is an error, so no environment can forget it.
prevent_destroy = local.env.prevent_destroy

remote_state {
  backend = "azurerm"
  generate = {
    path      = "backend.tf"
    if_exists = "overwrite_terragrunt"
  }
  config = {
    resource_group_name  = "rg-shared-tfstate"
    storage_account_name = local.env.state_account
    container_name       = local.env.state_container
    # One key per stack, derived from its folder, e.g. hub/shared-services/terraform.tfstate
    key = "${path_relative_to_include()}/terraform.tfstate"
    # Entra ID only; shared keys are disabled on the account.
    use_azuread_auth = true
    # No use_oidc here: CI sets ARM_USE_OIDC=true, locally the az CLI login is used.
  }
}

# No required_providers block is generated here. The provider pin lives in each
# module's versions.tf, and Terraform rejects a second declaration.
generate "provider" {
  path      = "provider.tf"
  if_exists = "overwrite_terragrunt"
  contents  = <<-EOF
    provider "azurerm" {
      features {}
      subscription_id     = "${local.env.subscription_id}"
      storage_use_azuread = true
    }
  EOF
}

# Every stack receives these; its own inputs are merged on top.
inputs = {
  env             = local.env.env
  edition         = local.env.edition
  location        = local.env.location
  subscription_id = local.env.subscription_id
  settings        = local.env.settings
  tags = {
    env         = local.env.env
    edition     = local.env.edition # Conftest and Azure Policy read this tag
    owner       = "platform"
    cost-center = "platform"
  }
}

# Infrastructure as Code: Terraform with Terragrunt

*Owner: Mahmood Rajput · Status: planned · ADRs: [0001](../adr/0001-base-and-enterprise-editions.md), [0003](../adr/0003-persistent-key-vault.md)*

Terraform describes the resources; Terragrunt wires the stacks together. Modules stay plain Terraform with no Terragrunt inside them. Governance (management groups, Azure Policy, PIM) is Terraform too — one toolchain, one set of tests.

## What Terragrunt solves here

The hub is split into four stacks so no single apply runs longer than 30 minutes and the slow management cluster never blocks the rest. With plain Terraform that split creates these problems, repeated for every spoke environment:

| Problem with plain Terraform | What Terragrunt does instead |
| --- | --- |
| Every stack repeats its `backend` and `provider` blocks, across four hub stacks, four global stacks and two spoke environments | `root.hcl` declares the backend and provider once and generates them into every stack. The state key comes from the folder path, so it cannot be copied wrong |
| A downstream stack reads upstream values through `terraform_remote_state` with a hardcoded state key | A `dependency` block points at the upstream folder. Terragrunt reads that stack's outputs and passes them in as inputs |
| The apply order lives in `up.sh` and `down.sh` and has to be kept in sync by hand | `terragrunt run --all apply` builds the dependency graph and applies in order; `run --all destroy` reverses it. Independent stacks run in parallel |
| Environment values (subscription, region, edition) are repeated in each stack's tfvars | `env.hcl` per environment holds `stacks`, `settings` and per-env variables, merged into every stack's inputs |
| Which stacks run in which environment is decided by logic in a shell script | Each environment's `env.hcl.stacks` lists exactly which stacks exist; every stack checks that list through an `exclude` block |

```mermaid
flowchart LR
    ROOT[root.hcl<br/>backend + provider, once]
    GLOBAL[_global<br/>foundation · governance · monitoring · github<br/>persistent, never destroyed]

    subgraph HUB[terraform/live/hub]
        direction LR
        NET[network]
        SH[shared-services]
        MGMT[mgmt-cluster]
        OBS[alerts]
        NET --> SH --> MGMT --> OBS
    end

    RUN[[terragrunt run --all apply<br/>order computed from dependencies]]

    ROOT -.->|include| HUB
    GLOBAL -->|resource groups, identities,<br/>Log Analytics workspace| HUB
    RUN --> HUB

    classDef cfg fill:#e1f5ee,stroke:#0f6e56
    classDef stack fill:#efedff,stroke:#7c3aed
    class ROOT,GLOBAL cfg
    class NET,SH,MGMT,OBS stack
```

## Persistent layer: `terraform/live/_global`

Everything else is created at the start of a working session and destroyed at the end. Four stacks are not, because the next session cannot start without them:

| Stack | Holds | Why it stays |
| --- | --- | --- |
| `foundation` | Every `rg-<env>-<purpose>` resource group, `rg-ci-test`, the OIDC identities with their federated credentials and role assignments, budgets, the read-only identity Claude Code uses, a storage account for cost exports, the three Key Vaults (hub, dev, prod) with their `privatelink.vaultcore.azure.net` DNS zone — see [ADR 0003](../adr/0003-persistent-key-vault.md) | CI identities hold rights only on their environment's resource groups. If a teardown deleted the groups, it would delete those role assignments and budgets with them, and the next session's pipeline could create nothing. Key Vaults carry 90-day soft delete and purge protection and hold externally-provided secrets that must survive teardown. `foundation` holds only what must exist before the first session and must survive teardown. Anything else belongs in another stack |
| `governance` | Management groups, policy definitions, initiatives, assignments and exemptions; Entra groups, PIM eligibilities, break-glass accounts | Policy is the guardrail every session is applied against |
| `monitoring` | One Log Analytics workspace with a daily cap, Activity Log and Entra diagnostic settings, the action group, security alert rules | Security alerts keep working between sessions, every diagnostic setting has a fixed target, and no soft-deleted workspace name blocks the next build |
| `github` | The GitHub environments with their deployment branch rules, branch protection on `main`, repository security settings — see [ADR 0020](../adr/0020-github-settings-as-code.md) | Every federated credential trusts an environment by name, so the environments must exist, and be restricted to `main` where needed, before any CI job runs |

- The engineer plans and applies these stacks locally with their own rights, one at a time. CI runs only the static checks and module tests on them, and never plans or applies them, because their rights reach the whole subscription ([ADR 0019](../adr/0019-global-state-and-plan-access.md)). Their state lives in `tfstate-global`.
- Each `_global` stack gets Terragrunt's `prevent_destroy = true` from the `prevent_destroy` flag in its `env.hcl` (see [Decisions the root configuration implements](#decisions-the-root-configuration-implements)), so a `run --all destroy` from `terraform/live` stops at them.
- Every other stack looks up its resource group with a data source instead of creating it. Empty resource groups cost nothing.
- Running cost between sessions is a few euros a month (see [Cost Estimate](14-cost-estimate.md)).

## Repository layout

```text
terraform/
├── modules/                        # plain Terraform, no Terragrunt inside
│   ├── network/  shared-services/  aks/  ingress/  postgres/   # ingress = Application Gateway for Containers
│   ├── storage/  backup/  alerts/  keyvault/  acr/
│   ├── argocd-registration/  github-runner/
│   └── foundation/  governance/  monitoring/  github-repo/  # used by _global
├── bootstrap/                      # state storage account and per-env containers, applied once with plain Terraform
└── live/
    ├── root.hcl                    # backend, provider, common tags; reads env.hcl per-env variables
    ├── hub-provider.hcl            # second azurerm provider (alias "hub"); included only by units that create resources in the hub
    ├── _global/                    # persistent layer, prevent_destroy
    │   ├── env.hcl                 # prevent_destroy = true, state_container = "tfstate-global"
    │   ├── foundation/  governance/  monitoring/  github/
    ├── hub/
    │   ├── env.hcl                 # env = "hub", edition = "base", location; subscription_id, state_account, state_container from ARM_* vars
    │   ├── network/terragrunt.hcl          # VNet, subnets (incl. reserved GatewaySubnet and resolver subnets), NAT Gateway, private DNS zones incl. the AKS API zone
    │   ├── shared-services/terragrunt.hcl  # Key Vault PE + zone link (vault itself is persistent, ADR 0003), ACR + image mirror, Bastion (by session), hub runner
    │   ├── mgmt-cluster/terragrunt.hcl  # AKS, then ArgoCD and the root app, once
    │   └── alerts/terragrunt.hcl           # Azure Monitor alerts on PaaS metrics and management cluster readiness
    ├── dev/
    │   ├── env.hcl                 # stacks + settings; subscription_id, state_account, state_container from ARM_*_DEV vars
    │   ├── network/  aks/  ingress/  postgres/  storage/   # Redis runs in-cluster, no stack
    │   └── argocd-registration/   # registers the cluster with ArgoCD (see 08-deployment-workflow.md)
    └── prod/                       # same shape, same stacks, upgraded settings in env.hcl; plus backup/ (Backup vault for Azure Backup for AKS)
```

Only Base Edition modules and stacks exist in `terraform/`. Enterprise Edition components are documented as a per-component playbook in [Enterprise Components](enterprise-components.md) and built per customer requirement. Each environment's `env.hcl` holds `stacks` (which stacks run in that environment) and `settings` (per-environment sizing); there is no global switch. See [ADR 0001](../adr/0001-base-and-enterprise-editions.md) point 5. Guards are in [Deployment Control](06-deployment-control.md).

Hub stacks have no numeric prefixes. Terragrunt takes the apply order from the `dependency` blocks, not from folder names, and `root.hcl` compares each folder name with `env.hcl.stacks`: with a prefix, `02-shared` would never match `shared`, so every hub stack would be excluded. The names also say what each stack builds. The hub order is `network`, `shared-services`, `mgmt-cluster`, `alerts`.

## Stack overview

Every stack in one place. Contents, phases and appliers come from the sections of this file, [Deployment Control](06-deployment-control.md), [Deployment Workflow](08-deployment-workflow.md) and [Delivery Plan](19-delivery-plan.md); those files win if they disagree. The `dev` and `prod` stacks use the same names. Prod is design plus one recorded walkthrough ([ADR 0010](../adr/0010-delivery-scope.md)).

| Environment | Stack | Holds | Built in | Applied by |
| --- | --- | --- | --- | --- |
| `_global` | `foundation` | Resource groups, CI identities, role assignments, budgets, `sp-claude-reader`, Key Vaults, cost-export storage | 1b | The engineer, locally |
| | `monitoring` | Log Analytics with a daily cap, Activity Log, action group, first alerts | 1b | The engineer, locally |
| | `github` | GitHub environments, branch protection, repository settings | 1b | The engineer, locally |
| | `governance` | Management groups, Azure Policy, Entra groups, PIM | 2 | The engineer, locally |
| `hub` | `network` | Hub VNet, subnets, NAT Gateway, private DNS zones | 3 | CI, GitHub-hosted runner |
| | `shared-services` | Key Vault private endpoint, ACR with image mirror, Bastion, hub runner | 3 | CI, GitHub-hosted runner |
| | `mgmt-cluster` | Management AKS, then ArgoCD and the root app, once | 3 | CI, hub runner |
| | `alerts` | Azure Monitor alerts, management cluster readiness | 3 | CI, hub runner |
| `dev` | `network` | Dev VNet and its peering to the hub | 3 | CI, hub runner |
| | `aks` | The dev cluster | 3 | CI, hub runner |
| | `argocd-registration` | Cluster registration, the cluster secret with Azure values | 3 | CI, hub runner |
| | `ingress` | Application Gateway for Containers | 4 | CI, hub runner |
| | `postgres` | PostgreSQL Flexible Server | 4 | CI, hub runner |
| | `storage` | Blob Storage | 4 | CI, hub runner |
| `prod` | the six dev stacks, plus `backup` | Same shape with upgraded settings; `backup` is the Backup vault for Azure Backup for AKS | 5 | CI, gated apply, one stack per job |

`terraform/bootstrap` is not a stack: plain Terraform, applied once by the engineer, creating the state account and its containers.

## Root configuration

```hcl
# terraform/live/root.hcl
# Written once. Every stack includes it, so backend and provider config
# cannot drift between stacks.

locals {
  env = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals

  # In an included file, get_terragrunt_dir() is the including stack's folder,
  # so "unit" is e.g. "aks" for terraform/live/dev/aks.
  unit = basename(get_terragrunt_dir())

  # True only if this stack is listed for this environment in env.hcl.stacks.
  # Every stack's exclude block reads this value.
  enabled = contains(local.env.stacks, local.unit)
}

# Set once here from the flag in env.hcl: true for _global, false for the rest.
prevent_destroy = local.env.prevent_destroy

remote_state {
  backend = "azurerm"
  generate = {
    path      = "backend.tf"
    if_exists = "overwrite_terragrunt"
  }
  config = {
    resource_group_name  = "rg-shared-tfstate"
    storage_account_name = local.env.state_account     # from env.hcl, read from ARM_STATE_ACCOUNT_* var
    container_name       = local.env.state_container   # e.g. "tfstate-hub", "tfstate-dev", "tfstate-prod"
    # One key per stack, derived from its folder, e.g. hub/shared-services/terraform.tfstate
    key                  = "${path_relative_to_include()}/terraform.tfstate"
    use_azuread_auth     = true   # Entra ID only; shared keys are disabled on the account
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
      subscription_id     = "${local.env.subscription_id}"   # from env.hcl, read from ARM_SUBSCRIPTION_ID_* var
      storage_use_azuread = true   # data-plane calls use Entra ID, never account keys
    }
  EOF
}

# Every stack receives these; its own inputs are merged on top.
inputs = {
  env             = local.env.env
  edition         = local.env.edition
  location        = local.env.location
  subscription_id = local.env.subscription_id   # every module declares this variable
  settings        = local.env.settings
  tags = {
    env         = local.env.env
    edition     = local.env.edition   # Conftest and Azure Policy read this tag (see 06-deployment-control.md)
    owner       = "platform"
    cost-center = "platform"
  }
}
```

```hcl
# terraform/live/hub/env.hcl
locals {
  env             = "hub"
  edition         = "base"
  location        = "swedencentral"   # everything this repository deploys runs here, see ADR 0016; customer deployments default to West Europe, see ADR 0013
  prevent_destroy = false   # every env.hcl sets this explicitly; a missing flag is an error
  # Per-environment variables: in Base Edition all ARM_SUBSCRIPTION_ID_* hold the same ID.
  # A missing variable fails at once: there are no defaults.
  # Moving an environment to its own subscription changes these values; resources that
  # already exist stay where they are (see 02-subscription-model.md).
  subscription_id = get_env("ARM_SUBSCRIPTION_ID_HUB")
  state_account   = get_env("ARM_STATE_ACCOUNT_HUB")
  state_container = "tfstate-hub"

  stacks = ["network", "shared-services", "mgmt-cluster", "alerts"]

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
```

```hcl
# terraform/live/_global/env.hcl
locals {
  env             = "_global"
  edition         = "base"
  location        = "swedencentral"
  prevent_destroy = true   # the persistent layer is never destroyed by a run --all destroy
  subscription_id = get_env("ARM_SUBSCRIPTION_ID_GLOBAL")
  state_account   = get_env("ARM_STATE_ACCOUNT_GLOBAL")
  state_container = "tfstate-global"   # fixed value, see ADR 0019

  stacks = []   # starts empty; each stack story adds its own entry

  settings = {}
}
```

## Second provider for hub resources

`root.hcl` generates one `azurerm` provider per unit, for the unit's own subscription. A spoke `network` unit also creates resources in the hub: the hub side of the peering and the private DNS zone links. With one subscription per environment those resources sit in another subscription, so one provider is not enough, and a role assignment alone does not fix that.

A separate file holds the second provider. A unit that can change hub resources shows it in its own `terragrunt.hcl`, and no other unit receives it.

```hcl
# terraform/live/hub-provider.hcl
# Hub-side resources created by spoke units (peering, DNS zone links).
# Same subscription in Base Edition, a different one in Enterprise Edition.
generate "provider_hub" {
  path      = "provider_hub.tf"
  if_exists = "overwrite_terragrunt"
  contents  = <<-EOF
    provider "azurerm" {
      alias               = "hub"
      features {}
      subscription_id     = "${get_env("ARM_SUBSCRIPTION_ID_HUB")}"
      storage_use_azuread = true
    }
  EOF
}
```

Only `hub/network`, `dev/network` and `prod/network` include it, next to the `root` include:

```hcl
include "hub_provider" {
  path = find_in_parent_folders("hub-provider.hcl")
}
```

The `network` module uses `provider = azurerm.hub` for hub-side resources only, and declares `configuration_aliases = [azurerm.hub]` in its `versions.tf`, which makes the need for a hub provider explicit. A root module that declares `configuration_aliases` works together with the generated provider block; this was tested with OpenTofu 1.10.6 and the built-in provider, and is still to be confirmed with Terraform 1.17.3 and `azurerm` when the module is written. The seam test `seam_hub_provider.tftest.hcl` mocks both the default `azurerm` provider and the `hub` alias, and proves that the plan is valid with a hub provider that is separate from the default one (see [Testing](07-testing.md)).

Only jobs that run a `network` unit need `ARM_SUBSCRIPTION_ID_HUB` in addition to their own variables. No `env.hcl` carries a hub subscription value.

## Decisions the root configuration implements

These are decided here and built in AB#85, the story that writes the real `root.hcl` and `env.hcl` files.

- **No defaults for `ARM_*` variables.** A missing variable fails at once with a clear error. CI sets dummy values for `terragrunt hcl validate`. An engineer needs these locally: `ARM_SUBSCRIPTION_ID_<ENV>` and `ARM_STATE_ACCOUNT_<ENV>` for each environment they run (`GLOBAL`, `HUB`, `DEV`, `PROD`), plus `ARM_SUBSCRIPTION_ID_HUB` when they run a `network` unit. `state_container` is a fixed value in each `env.hcl`, not a variable.
- **`env.hcl.stacks` lists only stacks whose folder exists.** The lists start empty, and each stack story adds its own entry. The full lists in [Deployment Control](06-deployment-control.md) are the end state.
- **`prevent_destroy` is set once.** `root.hcl` reads it from the `prevent_destroy` flag in `env.hcl`: `true` for `_global`, `false` for hub, dev and prod. Every `env.hcl` sets the flag explicitly, and a missing flag is an error. On Terragrunt 1.2.4, `terragrunt render` shows the value in every stack that includes `root.hcl` (`true` in `_global`, `false` elsewhere); `terragrunt run --all destroy` from `_global` excludes every unit there and runs none (tested by the engineer on a local-backend fixture, AB#85). Fallback: set `prevent_destroy = true` in each `_global` stack.
- **`root.hcl` generates no `required_providers` block.** The pin stays in each module's `versions.tf`, because Terraform rejects a duplicate.
- **The spot and Bastion locals are not in `root.hcl`.** The lookup on `settings.aks` fails in `_global`, where there is no `aks` setting. `PLATFORM_SPOT` and `PLATFORM_BASTION` come with the stacks that need them (`aks` and `shared-services`).

## A stack with dependencies

```hcl
# terraform/live/hub/shared-services/terragrunt.hcl

include "root" {
  path   = find_in_parent_folders("root.hcl")
  expose = true
}

# Identical in every stack. Whether this stack is deployed is decided only by
# env.hcl.stacks, never here.
# plan and apply are blocked when the stack is not listed; destroy stays allowed
# so that teardown always reaches it.
exclude {
  if      = !include.root.locals.enabled
  actions = ["plan", "apply"]
  no_run  = true   # also blocks a direct `terragrunt apply` in this folder
}

terraform {
  source = "${get_repo_root()}/terraform/modules//shared-services"
}

dependency "network" {
  config_path = "../network"

  # Lets plan and validate run in CI before network has been applied.
  # Never allowed for apply or destroy: apply must read real outputs, and a
  # destroy against mocked IDs would ask Azure to delete fake resources — a no-op
  # on a never-applied downstream, but a silent orphan risk if the downstream
  # was applied against a previous real upstream. Upstream must be re-applied
  # before downstream can be destroyed.
  mock_outputs = {
    private_endpoint_subnet_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-hub-network/providers/Microsoft.Network/virtualNetworks/vnet-hub/subnets/snet-private-endpoints"
    private_dns_zone_ids       = {}
  }
  mock_outputs_allowed_terraform_commands = ["validate", "plan"]
}

inputs = {
  private_endpoint_subnet_id = dependency.network.outputs.private_endpoint_subnet_id
  private_dns_zone_ids       = dependency.network.outputs.private_dns_zone_ids
}
```

Spokes depend on the hub the same way. `dev/network` depends on `../../hub/network` for the hub VNet ID and the session-scoped private DNS zone IDs, on `../../_global/foundation` for the persistent `privatelink.vaultcore.azure.net` zone and the dev Key Vault resource, and `dev/aks` depends on `../network` and `../../hub/shared-services` for subnets and ACR. The network module's seam variables (`outbound_type`, `firewall_private_ip`) mean adding Azure Firewall is one new hub stack plus a dependency — no module change. This seam is proven by seam tests per [Testing](07-testing.md).

## Module versioning

Modules start as local paths so they can change quickly while a phase is built. Once a module is reviewed and frozen, it is tagged (`modules/network/v1.0.0`) and stacks switch to a Git source pinned to that tag. Prod moves to a new module version only after dev has run it, which is the same promotion rule as application images. Tags and the platform changelog are created by release-please from conventional commits.

**Provider pin.** Every module declares `required_providers` with `azurerm` pinned to one concrete minor (`version = "~> 5.0"`, moved from 4.20 by AB#112 and shared by every module through a tiny `versions.tf` template). A provider bump is a PR of its own: edit the pin, re-run every module's `terraform test`, and only then tag the module versions that moved. The pin covers azuread, kubernetes and helm the same way. Unpinned providers would let `terraform init` resolve a different minor between dev and prod and silently change cluster behavior.

## Version context and caveats

- Commands follow the Terragrunt 1.x CLI (`run --all`, `hcl fmt`, `exclude`, `--filter`, `TG_` environment variables). Older releases used `run-all`, `hclfmt`, `skip`, `--queue-exclude-dir` and `TERRAGRUNT_` variables. Pin the Terragrunt version in CI and in the devcontainer. The platform's own variables use the `PLATFORM_` prefix so they never collide with Terragrunt's `TG_` variables.
- Terragrunt 1.x no longer creates the backend storage implicitly, so the state storage account is created once in `terraform/bootstrap/` with plain Terraform.
- Behavior of the `exclude` block with `no_run`, tested on Terragrunt 1.2.4 (AB#85): `plan` and `apply` in an unlisted stack do not run. Terragrunt logs "Early exit … due to exclude block with no_run = true" and **exits with code 0**, so a script must not read a zero exit code as a plan or apply that ran. `destroy` in an unlisted stack still runs (it found nothing to destroy on the fixture), so a stack removed from the list can still be destroyed. The engineer ran the `apply` and `destroy` checks on a fixture with a local backend (no Azure).
- Mock outputs make a plan possible, not meaningful. A plan that used mocks says nothing about the real upstream values, so CI marks it as such, and an apply never uses mocks.
- Terragrunt is an extra tool to install, pin and teach. For a single small stack it is not worth it; here it pays off because there are four hub stacks, four global stacks and two spoke environments, with Enterprise Edition components that would add more when a customer needs them.


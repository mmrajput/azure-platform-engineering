# Deployment Control and Apply Rules

*Owner: Mahmood Rajput · Status: planned · ADRs: [0001](../adr/0001-base-and-enterprise-editions.md), [0002](../adr/0002-prod-approval-gate.md), [0003](../adr/0003-persistent-key-vault.md) · Requirements: CON-05, FR-03, NFR-08*

Which stacks are deployed in which environment, how to exclude them, and who may apply what. Terragrunt setup is in [Infrastructure as Code](05-iac-terragrunt.md); stack run-order is in [Deployment Workflow](08-deployment-workflow.md).

## Controlling what is deployed, and where

Three independent layers decide what reaches Azure — a new stack is off everywhere until it is added to a list, so nothing deploys by accident:

| Layer | Question it answers | Where it lives | Changed by |
| --- | --- | --- | --- |
| Folder tree | Can this stack exist in this environment at all? | `terraform/live/<env>/<stack>/` | A PR that adds the folder |
| Deployment list | Is this stack deployed in this environment? | `stacks` in each environment's `env.hcl` | A PR that edits the list |
| Command scope | Which listed stacks does this one run touch? | The folder you run from, plus `--filter` | The person or workflow running it |

### The deployment list

Each environment's `env.hcl` is the single place that states what runs there. Reading `env.hcl.stacks` answers "what is deployed in prod?" without opening any stack. Only Base Edition stacks exist in the tree; Enterprise Edition components have no stacks to list. The lists below are the end state. In the real `env.hcl` files the lists start empty and name only stacks whose folder exists; each stack story adds its own entry (see [Decisions the root configuration implements](05-iac-terragrunt.md#decisions-the-root-configuration-implements)). Every `env.hcl` also sets the `prevent_destroy` flag explicitly: `true` for `_global`, `false` for hub, dev and prod.

```hcl
# terraform/live/dev/env.hcl  (excerpt — see ADR 0001 for the full example)
locals {
  env             = "dev"
  edition         = "base"
  prevent_destroy = false
  subscription_id = get_env("ARM_SUBSCRIPTION_ID_DEV")
  state_account   = get_env("ARM_STATE_ACCOUNT_DEV")
  state_container = "tfstate-dev"

  # Which stacks are deployed. A stack not listed here is not planned or applied,
  # even if its folder exists.
  stacks = ["network", "aks", "ingress", "postgres", "storage", "argocd-registration"]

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
```

```hcl
# terraform/live/prod/env.hcl  (same stacks, upgraded Base Edition settings)
locals {
  env             = "prod"
  edition         = "base"
  prevent_destroy = false
  subscription_id = get_env("ARM_SUBSCRIPTION_ID_PROD")
  state_account   = get_env("ARM_STATE_ACCOUNT_PROD")
  state_container = "tfstate-prod"

  stacks = ["network", "aks", "ingress", "postgres", "storage", "argocd-registration", "backup"]

  settings = {
    aks = {
      zones         = [1, 2, 3]
      sku_tier      = "Standard"
      outbound_type = "userAssignedNATGateway"
    }
    postgres = {
      sku            = "GP_Standard_D2ds_v5"
      ha_mode        = "ZoneRedundant"
      geo_backup     = true
      retention_days = 35
    }
    blob = {
      prod_media_redundancy = "ZRS"
    }
    network = {
      firewall_private_ip     = null
      ddos_protection_plan_id = null
    }
  }
}
```

`root.hcl` turns `env.hcl.stacks` into a single `enabled` value for each stack (see Root configuration in [Infrastructure as Code](05-iac-terragrunt.md)), and every stack carries the same `exclude` block (see A stack with dependencies in [Infrastructure as Code](05-iac-terragrunt.md)). Excluding a stack therefore never means editing the stack.

**Spot capacity in Base Edition.** `Standard_D2as_v5` spot in West Europe is routinely evicted and sometimes unavailable at creation; a working session that waits on a flaky spot pool during a live session is worse than a working session that costs €0.13/hour more. The `aks` module takes `use_spot` and `user_node_vm_size` as inputs and renders either a spot or an on-demand user pool. Two levers switch:

- **Per session:** `PLATFORM_SPOT=false scripts/up.sh all` sets `use_spot = false` for that session only. This is the live-session default and is the only one that matters for the recording.
- **Per env.hcl:** the default setting in `dev/env.hcl` is `use_spot = true` for background-work sessions. If spot eviction becomes a pattern across sessions (recorded in `docs/cost/sessions.md`), flip it to `false` and accept the cost delta below.

The cost delta is small and is the full "fallback" path — no second node pool, no extra module logic:

| User pool mode | Price per hour per node (D2as v5, West Europe) | Delta on the €1.60/hour Base Edition total (two user nodes) |
| --- | --- | --- |
| Spot (`use_spot = true`) | €0.019 (Retail Prices API, 26 November 2026; can change) | baseline |
| On-demand (`use_spot = false`) | €0.0848 (Azure Pricing Calculator, 26 November 2026) | +€0.13/hour, about +€1.30 per 10-hour session |

A session that normally runs at €1.60/hour becomes €1.73/hour on the on-demand fallback; a hub and dev session without prod goes from €0.79 to €0.92/hour. The 10-session worst case moves by about €13 at most. See [Cost Estimate](14-cost-estimate.md) for the full Base Edition breakdown.

Prod-grade policy rules (zone-redundant PostgreSQL, geo-redundant backup, 35-day retention) are assigned at prod resource group scope. The PostgreSQL rules have effect **Deny**, because Base Edition prod PostgreSQL is General Purpose with zone-redundant HA ([ADR 0021](../adr/0021-prod-postgresql-general-purpose.md)); dev stays Burstable and single-zone. The zone-redundant rule for prod storage has effect **Deny** as well, because prod media is ZRS ([ADR 0022](../adr/0022-prod-media-zone-redundant-storage.md)). The other `require-*` rules keep effect **Audit**, and a rule switches to **Deny** when a setting is adopted (see [Governance](04-governance-enterprise-layer.md) and [Testing](07-testing.md)).

For a single run, `--filter` narrows the scope further without touching any file, for example `--filter '!./storage'`. Use it for one-off runs only; anything that should hold next time belongs in the deployment list.

### Rules that keep the list safe

- **Destroy before you remove.** Removing a stack from the list stops plan and apply — it does not delete what is already running. To retire a stack: `terragrunt destroy` in its folder first (through the prod workflow for prod stacks), confirm state is empty, then remove from the list in the same PR.
- **Dependencies must be listed too.** If `prod/aks` is listed, everything it depends on (`prod/network`, `hub/shared-services`) must be listed as well. Mock outputs are never allowed for apply, so an enabled stack depending on an excluded one fails at apply time.
- **Teardown must actually finish.** Resources bill until deleted. Common blockers: delete locks on prod data resources and Backup vault soft delete. The prod destroy workflow removes locks first; the Backup vault carries a per-build suffix and runs with soft delete off; Key Vault is in the persistent layer and `terragrunt destroy` never reaches it ([ADR 0003](../adr/0003-persistent-key-vault.md)). `down.sh` lists remaining resources and fails if any are left. Hourly costs in [Cost Estimate](14-cost-estimate.md).
- **Destroy is never excluded.** The `exclude` block blocks only `plan` and `apply`, so `run --all destroy` reaches every stack. A stack never applied has empty state; its destroy is a no-op. The `_global` stacks are the exception: `prevent_destroy`, set from the flag in their `env.hcl`, stops them.

`scripts/check-units.sh` enforces these rules in CI on every PR that touches `terraform/live/`:

| Check | Fails when |
| --- | --- |
| Unknown names | An `env.hcl.stacks` list names a stack whose folder does not exist (a typo) |
| Orphan folders | A stack folder is not listed for its environment in any `env.hcl` (folders for a phase still in progress are allowed if marked as planned) |
| Broken dependencies | `terragrunt dag graph` shows an enabled stack depending, through an enabled dependency block, on an excluded stack |
| Still running | An unlisted stack still has resources in its state, meaning it was removed from the list without being destroyed |
| CI mismatch | A listed stack that does not exist on disk fails the PR (guard 2) |

The same script prints the deployment list as an environment-by-stack table in the PR comment whenever any `env.hcl` stacks list changes, so the reviewer sees exactly what goes on and off.

### Guards

Four independent guards enforce what can and cannot be deployed. Each works on its own, and together they are defense in depth. See [ADR 0001](../adr/0001-base-and-enterprise-editions.md) point 8.

| # | Guard | Where it lives | What it stops |
| --- | --- | --- | --- |
| 1 | Stack list | `env.hcl.stacks` + `scripts/check-units.sh` + a Conftest rule on the plan | A stack not listed for an environment cannot be planned or applied. |
| 2 | CI mismatch | `scripts/check-units.sh` | A listed stack that does not exist on disk fails the PR. |
| 3 | Edition tag match | `policy/edition.rego`, run on every stack's plan JSON | Every resource must carry an `edition` tag that matches its stack's `edition`. In this repository that collapses to `edition = base` for every resource, because only Base Edition stacks exist in the tree. (See [Testing](07-testing.md)) |
| 4 | Budget guard | Azure Policy, Deny effect, at subscription scope + €500 budget alert | Denies a named list of expensive SKUs and services (Azure Firewall, Front Door Premium, VPN Gateway above Basic, DNS Private Resolver, DDoS, Managed Grafana, Sentinel, Fabric capacity, PostgreSQL GP with ZoneRedundant HA, RA-GZRS storage outside the state account, Managed Redis) and alerts on the hard €-cap. The PostgreSQL rule has its own assignment that excludes `rg-prod-postgres` ([ADR 0021](../adr/0021-prod-postgresql-general-purpose.md)). A time-boxed exemption is available for spikes. |

## Apply rules per environment

`run --all plan` is always allowed; it is read-only. Apply is where the environments differ, because blast radius is what matters. Every apply runs from merged `main`.

| Environment | Who applies | Scope of an apply | `run --all apply` |
| --- | --- | --- | --- |
| global | The engineer locally, with their own rights | One stack at a time | Never; `prevent_destroy` also blocks destroy |
| hub | The `up` workflow; `network` and `shared-services` on a GitHub-hosted runner, the rest on the hub runner | The whole hub, in dependency order | Only through the `up` and `down` workflows |
| dev | The `up` workflow, or the `apply` workflow for one stack | One stack, or the whole environment | Allowed |
| prod | The `apply` workflow only, through the `prod` GitHub environment (prod required reviewers: none in Base Edition (one engineer); enabled when a second engineer joins — see [ADR 0002](../adr/0002-prod-approval-gate.md)) | One stack per job; several changed stacks run as separate jobs in dependency order | Never |

Prod is held to one stack per apply so that a change to the prod AKS stack can never carry prod PostgreSQL along with it. The `block-prod.sh` hook blocks prod commands from Claude Code, and `up.sh` refuses `prod`.

## Daily commands

| Task | Command |
| --- | --- |
| Spin up the platform (hub and dev per the list) | `scripts/up.sh all` (starts the `up` workflow and follows its log) |
| Spin up one environment | `scripts/up.sh dev` |
| Session with a UI to show | `PLATFORM_BASTION=true scripts/up.sh all` |
| Live session | `PLATFORM_SPOT=false scripts/up.sh all` |
| Deploy or update one stack | Run the `apply` workflow with the environment and stack as inputs |
| Deploy prod | The `apply` workflow for `prod`; it waits for approval |
| Tear down prod | The `destroy` workflow for `prod`; it waits for approval |
| Tear down everything else | `scripts/down.sh all` (refuses while prod still has resources, because prod peers to the hub) |
| Apply a global stack | `terragrunt apply` inside `terraform/live/_global/<stack>`, locally |
| Plan one environment | `terragrunt run --all --working-dir terraform/live/dev -- plan` |
| Deploy an environment except one stack, once | `terragrunt run --all --working-dir terraform/live/dev --filter '!./storage' -- apply` (in the `apply` workflow) |
| See what is deployed where | `scripts/check-units.sh --print` |
| Show the dependency order | `terragrunt dag graph` |
| Format HCL | `terragrunt hcl fmt` |

`scripts/up.sh <env|all>` and `scripts/down.sh <env|all>` are thin wrappers: they start the `up` or `down` workflow with the environment and the per-session overrides as inputs, follow it with `gh run watch`, and refuse `prod`. They hold no ordering and no list of stacks; Terragrunt takes the order from the dependency blocks, and each environment's `env.hcl.stacks` holds the list. Before destroying, the `down` workflow runs one `plan -detailed-exitcode` and records any drift in the run summary, which replaces a nightly drift check for environments that live only a few hours.

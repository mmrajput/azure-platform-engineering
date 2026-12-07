# Deployment Control and Apply Rules

Which stacks are deployed in which environment, how to exclude them, and who may apply what. The Terragrunt setup these rules build on is in [Infrastructure as Code](05-iac-terragrunt.md); where each stack runs is in [Deployment Workflow](08-deployment-workflow.md).

## Controlling what is deployed, and where

Three layers decide what reaches Azure. Each answers one question, and none of them overlaps with another:

| Layer | Question it answers | Where it lives | Changed by |
| --- | --- | --- | --- |
| Folder tree | Can this stack exist in this environment at all? | `terraform/live/<env>/<stack>/` | A PR that adds the folder |
| Deployment list | Is this stack deployed in this environment? | `units` in `_profiles/demo.hcl` | A PR that edits the list |
| Command scope | Which listed stacks does this one run touch? | The folder you run from, plus `--filter` | The person or workflow running it |

A stack is deployed only if all three agree: its folder exists, the profile lists it for that environment, and the command's scope includes it. As the number of modules grows, a new stack is off everywhere until it is added to a list, so nothing is ever deployed by accident.

### The deployment list

The profile file is the single place that states what runs where. Reading it answers "what is deployed in prod?" without opening any stack. There is one profile, `demo.hcl`, and it lists only Demo components (see the catalog in [Overview](01-overview.md)); Enterprise components have no stacks to list. The lists show the end state; a stack is added to them in the phase that builds it.

```hcl
# terraform/live/_profiles/demo.hcl
locals {
  # Which stacks are deployed, per environment. A stack not listed here is not
  # planned or applied, even if its folder exists.
  units = {
    global = ["foundation", "governance", "monitoring"]                           # persistent, see 04
    hub    = ["01-network", "02-shared", "03-mgmt-cluster", "04-observability"]
    dev    = ["network", "aks", "ingress", "postgres", "storage", "argocd-registration"]  # Redis runs in-cluster
    prod   = ["network", "aks", "ingress", "postgres", "storage", "argocd-registration", "backup"]
  }

  # Passed to every stack as Terraform inputs.
  sizing = {
    zones              = ["1"]
    system_node_count  = 1
    user_node_vm_size  = "Standard_D2as_v5"
    use_spot           = true          # PLATFORM_SPOT=false for live sessions; see spot capacity below
    postgres_sku       = "B_Standard_B1ms"
    outbound_type      = "userAssignedNATGateway"   # a NAT Gateway in every VNet
    bastion            = false         # PLATFORM_BASTION=true for a session that shows a UI
    defender           = false         # switched on for the phase 6 sessions that demonstrate it
    backup_soft_delete = "Off"         # so the Backup vault can always be deleted at teardown
  }
}
```

The Enterprise sizing is documented here so the gap is explicit, not so it can be deployed:

| Input | Demo | Enterprise |
| --- | --- | --- |
| `zones` | One zone | Three zones |
| Node pools | One system node, spot user pool, `Standard_D2as_v5` | Three system nodes, on-demand, `Standard_D4as_v5`, Standard tier |
| PostgreSQL | `B_Standard_B1ms`, 7-day point-in-time restore | `GP_Standard_D2ds_v5`, zone-redundant HA, 35 days, geo-redundant backup |
| `outbound_type` | `userAssignedNATGateway` | `userDefinedRouting` through Azure Firewall |
| Backup vault soft delete | Off | On (always-on for a regulated customer) |
| Environments | dev, prod | dev, qa, prod, data |

`root.hcl` turns the list into a single `enabled` value for each stack (see Root configuration in [Infrastructure as Code](05-iac-terragrunt.md)), and every stack carries the same `exclude` block (see A stack with dependencies in [Infrastructure as Code](05-iac-terragrunt.md)). Excluding a stack therefore never means editing the stack.

**Spot capacity in Demo.** `Standard_D2as_v5` spot in West Europe is routinely evicted and sometimes unavailable at creation; a working session that waits on a flaky spot pool during a live session is worse than a working session that costs €0.13/hour more. The `aks` module takes `use_spot` and `user_node_vm_size` as inputs and renders either a spot or an on-demand user pool. Two levers switch:

- **Per session:** `PLATFORM_SPOT=false scripts/up.sh all` sets `use_spot = false` for that session only. This is the live-session default and is the only one that matters for the recording.
- **Per profile:** `use_spot = true` in `demo.hcl` is the "background work" default. If spot eviction becomes a pattern across sessions (recorded in `docs/cost/sessions.md`), flip it to `false` and accept the cost delta below.

The cost delta is small and is the full "fallback" path — no second node pool, no extra module logic:

| User pool mode | Price per hour per node (D2as v5, West Europe) | Delta on the €1.27/hour Demo total (two user nodes) |
| --- | --- | --- |
| Spot (`use_spot = true`) | €0.019 (Retail Prices API, 26 November 2026; can change) | baseline |
| On-demand (`use_spot = false`) | €0.0848 (Azure Pricing Calculator, 26 November 2026) | +€0.13/hour, about +€1.30 per 10-hour session |

A session that normally runs at €1.27/hour becomes €1.40/hour on the on-demand fallback. The 10-interview worst case (€240–475 total) moves by about €13 at most. See [Cost Estimate](14-cost-estimate.md) for the full Demo breakdown.

Prod-grade policy rules (zone-redundant PostgreSQL, geo-redundant backup, 35-day retention) are written for resources tagged `profile = enterprise`. In the demo they are assigned and visible in the compliance view but never match, because the demo's prod is a promotion target, not a production copy (see [Governance](04-governance-enterprise-layer.md) and [Testing](07-testing.md)).

For a single run, `--filter` narrows the scope further without touching any file, for example `--filter '!./storage'`. Use it for one-off runs only; anything that should hold next time belongs in the deployment list.

### Rules that keep the list safe

- **Destroy before you remove.** Removing a stack from the list stops Terragrunt from planning or applying it. It does **not** delete what is already running in Azure. To retire a stack, run `terragrunt destroy` in its folder first (through the workflow for prod), confirm its state is empty, then remove it from the list in the same PR.
- **Dependencies must be listed too.** If `prod/aks` is listed, everything it depends on (`prod/network`, `hub/02-shared`) must be listed as well. An enabled stack that depends on an excluded one fails at apply, because mock outputs are never allowed for apply. A dependency block switched off with `enabled = false` does not count.
- **Teardown must actually finish.** Resources bill until they are deleted, and a destroy that stops halfway leaves the rest running. What commonly stops it: delete locks on prod data resources and Backup vault soft delete. The prod destroy workflow removes the locks first; the Backup vault name carries a per-build suffix and runs with soft delete off; Key Vault is in the persistent layer and `terragrunt destroy` never reaches it (see [ADR 0003](../adr/0003-persistent-key-vault.md)). `down.sh` ends by listing every resource still left in the platform resource groups, failing if the list is not empty. Costs per hour are in [Cost Estimate](14-cost-estimate.md).
- **Destroy is never excluded.** The `exclude` block blocks only `plan` and `apply`, so a `run --all destroy` reaches every stack, listed or not, and teardown leaves nothing behind. A stack that was never applied has empty state, and its destroy is a no-op. The `_global` stacks are the exception: `prevent_destroy` stops them.

`scripts/check-units.sh` enforces these rules in CI on every PR that touches `terraform/live/`:

| Check | Fails when |
| --- | --- |
| Unknown names | A list names a stack whose folder does not exist (a typo) |
| Orphan folders | A stack folder is not listed for its environment in `demo.hcl` (folders for a phase still in progress are allowed if marked as planned) |
| Broken dependencies | `terragrunt dag graph` shows an enabled stack depending, through an enabled dependency block, on an excluded stack |
| Still running | An unlisted stack still has resources in its state, meaning it was removed from the list without being destroyed |
| Enterprise stack in Demo list | Any stack whose folder header marks it `Enterprise` appears in `demo.hcl` (guard 2 of [ADR 0001](../adr/0001-enterprise-modules-in-repo.md)) |
| Policy carries the profile condition | Any policy definition whose name starts with `require-` (prod-grade or purge-protection rules in `_global/governance`) lacks a `tags.profile == "enterprise"` condition, which would make the rule match Demo resources |

The same script prints the deployment list and sizing as an environment-by-stack table in the PR comment whenever the profile file changes, so the reviewer sees exactly what goes on and off.

### Guards against deploying an Enterprise stack

[ADR 0001](../adr/0001-enterprise-modules-in-repo.md) keeps every Enterprise module and stack in the repository but forbids deploying any of them to this subscription. Four independent guards enforce that; each works on its own, and together they are defence in depth.

| # | Guard | Where it lives | What it stops |
| --- | --- | --- | --- |
| 1 | `demo.hcl` never lists an Enterprise stack | `terraform/live/_profiles/demo.hcl` | The stack's `exclude` block reads `include.root.locals.enabled`; an unlisted stack refuses `plan` and `apply` |
| 2 | `check-units.sh` fails the PR | `scripts/check-units.sh` (table above) | A Demo deployment list that names an Enterprise-tagged stack, caught in CI before merge |
| 3 | Conftest `policy/profile.rego` fails the plan | `policy/profile.rego`, run on every stack's plan JSON | A Demo plan whose resource changes include `tags.profile == "enterprise"` (see [Testing](07-testing.md)) |
| 4 | Azure Policy, effect Deny, at the Demo subscription scope | `_global/governance`; assignment scope = Demo subscription | Any resource creation with tag `profile = enterprise`, even if every repository check is bypassed. Last line of defence |

The interaction with the prod-grade rules in [Governance](04-governance-enterprise-layer.md) is written out in [ADR 0001](../adr/0001-enterprise-modules-in-repo.md): guard 4 fires first for the Demo, so the mg-prod rules never match; for an Enterprise customer, guard 4 is unassigned (or scoped only to non-prod) and the mg-prod rules then enforce the prod-grade SKUs.

## Apply rules per environment

`run --all plan` is always allowed; it is read-only. Apply is where the environments differ, because blast radius is what matters. Every apply runs from merged `main`.

| Environment | Who applies | Scope of an apply | `run --all apply` |
| --- | --- | --- | --- |
| global | The engineer locally, with their own rights | One stack at a time | Never; `prevent_destroy` also blocks destroy |
| hub | The `up` workflow; `01-network` and `02-shared` on a GitHub-hosted runner, the rest on the hub runner | The whole hub, in dependency order | Only through the `up` and `down` workflows |
| dev | The `up` workflow, or the `apply` workflow for one stack | One stack, or the whole environment | Allowed |
| prod | The `apply` workflow only, through the `prod` GitHub environment (**Enterprise:** required reviewers; **Demo:** none — see [ADR 0002](../adr/0002-prod-approval-gate.md)) | One stack per job; several changed stacks run as separate jobs in dependency order | Never |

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
| See what is deployed where | `scripts/check-units.sh --print demo` |
| Show the dependency order | `terragrunt dag graph` |
| Format HCL | `terragrunt hcl fmt` |

`scripts/up.sh <env|all>` and `scripts/down.sh <env|all>` are thin wrappers: they start the `up` or `down` workflow with the environment and the per-session overrides as inputs, follow it with `gh run watch`, and refuse `prod`. They hold no ordering and no list of stacks; Terragrunt takes the order from the dependency blocks, and the profile holds the list. Before destroying, the `down` workflow runs one `plan -detailed-exitcode` and records any drift in the run summary, which replaces a nightly drift check for environments that live only a few hours.

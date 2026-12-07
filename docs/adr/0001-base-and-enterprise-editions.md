# ADR 0001 — Base Edition and Enterprise Edition

- **Status:** Accepted
- **Decided by:** Mahmood Rajput, 2026-12-07
- **Applies to:** every layer — governance, network, IaC layout, deployment control, testing, workload contract, security, observability, storage/DR, cost, portfolio delivery plan, bootstrap, enterprise rollout.

Revised 2026-12-07.

## Short summary

The project switches from the **Demo vs Enterprise profile** model (one global switch, `profile = enterprise` tag, four guards, one-shot flip) to a **two-Edition** model. Every stack and resource carries `edition = base` or `edition = enterprise`; the label never changes. **Base Edition** is always deployed and is a small but faithful slice of the full design. **Enterprise Edition** components are additional stacks added one at a time when a real customer requirement calls for them. Upgrades inside Base Edition (zones, SKU, HA, redundancy, retention, tier) are settings in `env.hcl`, not components. Only Base Edition modules and stacks are built in this repository; Enterprise Edition stays as detailed documentation plus seam tests inside Base Edition modules, because without a customer's specification any Enterprise Edition module would be a guess.

## Context

The current model is defined in [ADR 0001](0001-base-and-enterprise-editions.md). Every Enterprise component has a Terraform module in `terraform/modules/<name>/`, a stack folder in `terraform/live/` and an entry in `terraform/live/_profiles/enterprise.hcl`. Every resource under those stacks carries `tags.profile = enterprise`. Four independent guards keep Enterprise stacks from being deployed to this subscription:

1. `terraform/live/_profiles/demo.hcl` never lists an Enterprise stack.
2. `scripts/check-units.sh` fails the PR on a mismatch.
3. `policy/profile.rego` fails a Demo plan that contains `tags.profile == "enterprise"`.
4. Azure Policy, effect Deny, at the Demo subscription scope, rejects any resource creation with `tags.profile == "enterprise"`.

The flip to Enterprise is a one-shot procedure in `enterprise-rollout.md`: unassign guard 4, copy `demo.hcl` to `enterprise.hcl`, change `profile = "demo"` to `profile = "enterprise"` in `terraform/live/root.hcl`, add every Enterprise stack and rebuild creation-time-fixed resources (AKS `outbound_type`, PostgreSQL zone-redundant HA).

Five problems with that model have accumulated:

- **The profile is a global switch, but sizing is per-environment.** Demo wants `zones = [1]` in dev and `zones = [1,2,3]` in prod inside the same subscription; "flip the profile" cannot express this because the profile is one value for the whole deployment.
- **"Demo" is misleading.** The platform this project delivers is the thing an engineer runs. Calling it "Demo" invites the reader to treat it as throwaway; it is not.
- **A one-shot flip encourages treating Enterprise as a mode.** Real customers don't buy "Enterprise" as a package — they buy Azure Firewall, or Front Door, or a DR region, one at a time, when a requirement forces it.
- **`tags.profile = enterprise` guards against an impossible situation.** The resources that would carry it don't exist in the deployed stack list. Guard 4 denies a tag that never appears; the risk it addresses ("an engineer manually creates an expensive resource") is not tag-shaped.
- **Writing Enterprise Edition modules without a customer specification is guesswork.** Region, compliance regime, SLA, traffic, on-premises connectivity and budget drive the module's shape. Any module built today is likely to be redone when a customer actually needs it — so it is wasted effort, and worse, it anchors future customer discussions to the wrong shape.

## Decision

Ten points, in the order the rest of the design should read them.

### 1. Two editions, set by tag, never changed

Every stack and every resource carries one of two tag values: `edition = base` or `edition = enterprise`. The label never changes on a resource; a resource is Base Edition or Enterprise Edition from creation to destruction. There is no third edition and no "mode".

**Terminology (strict).** In every doc, heading, table and diagram label, write exactly **Base Edition** and **Enterprise Edition**, capitalised, with no short forms. "Base", "Ent", "Enterprise version", "full version" are forbidden. The only lowercase forms are the tag values in code and config (`edition = base`, `edition = enterprise`). "Demo", "profile" and "version" are not edition terms. "Version" keeps only its existing meanings: release versions (v0.x) and module versions.

*Why: a strict label removes the ambiguity that sent the old model into a global switch.*

### 2. Base Edition is always deployed

Base Edition is the platform this project builds end to end. Its goal is to prove the architecture, the workflows and the repository structure work on a single engineer's budget. It is a small but faithful slice of the full design, not a throwaway demo.

*Why: the thing we deliver deserves a label that treats it as the deliverable.*

### 3. Enterprise Edition components are additional stacks

Enterprise Edition components are added to an environment when a requirement calls for them. Examples: Azure Firewall, VPN Gateway, DNS Private Resolver, DDoS Network Protection, Front Door Premium + WAF, Azure Managed Redis, Microsoft Sentinel, the DR region, the QA environment, the data platform, Azure Managed Grafana, automated remediation, Azure Arc, air-gapped delivery, the GPU node pool. Their job is high security and high scalability, including availability.

When a real customer needs one, it is built as a new module and a new stack, and enabled by one line in the target environment's `env.hcl` stack list (see point 10 for what "built" means in this repository).

*Why: "customer requirement" is a sharper trigger than "Enterprise mode".*

### 4. Upgrades inside Base Edition are settings, not components

Zones, SKU name and tier, PostgreSQL HA mode, storage redundancy, AKS tier, spot vs on-demand, retention, customer-managed keys and similar knobs are module variables, set per environment in `env.hcl`. Name the value by the requirement (`zones = [1,2,3]`), never by "enterprise". One environment can run upgraded settings while another does not.

*Why: dev and prod differ inside Base Edition; a global switch cannot express that.*

### 5. Two mechanisms, two places

Each environment's `env.hcl` holds both:

- `stacks` — which stacks run in this environment.
- `settings` — how big and resilient the Base Edition components are.

There is no global switch, no `_profiles/` folder, no `demo.hcl`, no `enterprise.hcl`, no `profile = "demo"` variable in `root.hcl`.

*Why: the two knobs are independent, so they live in the same file but in separate blocks.*

### 6. Rule for decisions fixed at creation time

If a choice cannot be changed after a resource is created, Base Edition picks the Enterprise Edition-compatible option whenever that option costs nothing. Examples: CIDR plan and subnet reservations (`AzureFirewallSubnet`, `GatewaySubnet`, resolver subnets), AKS network plugin and API access mode, PostgreSQL networking mode (private access / VNet integration), identity and RBAC scopes, naming conventions, and the subscription and state layout from point 9.

When the Enterprise Edition option costs money (e.g. `zones = [1,2,3]` on AKS, General Purpose PostgreSQL with zone-redundant HA, RA-GZRS media), Base Edition keeps it as a variable and the register in [`enterprise-components.md`](../architecture/enterprise-components.md#creation-time-decision-register) records that changing it needs a rebuild.

*Why: a seam that costs nothing is free insurance against redesign; a seam that costs money is a per-customer decision.*

### 7. Plug-in effects

Some Enterprise Edition components change Base Edition components when they are added. The two canonical examples:

- **Azure Firewall** — AKS `outbound_type` must change from `userAssignedNATGateway` to `userDefinedRouting`. On a BYO VNet cluster this is an in-place change via `az aks update --outbound-type userDefinedRouting`; expect brief connection disruption and a new egress IP. Any system that allowlists the egress IP must be updated.
- **Front Door Premium + WAF** — Application Gateway for Containers needs an origin lock keyed on `X-Azure-FDID` and the network security group restricts inbound to `AzureFrontDoor.Backend`.

Each Enterprise Edition component's documentation records its effects on Base Edition and whether the effect is in place or a rebuild.

*Why: a plug-in is only an extension if the extension is written down.*

### 8. Guards

| # | Guard | Where | What it stops |
| --- | --- | --- | --- |
| 1 | Stack list | `env.hcl.stacks` + `scripts/check-units.sh` + a Conftest rule on the plan | A stack not listed for an environment cannot be planned or applied. |
| 2 | CI mismatch | `scripts/check-units.sh` | A listed stack that does not exist on disk fails the PR. |
| 3 | Edition tag match | `policy/edition.rego` on plan JSON | Every resource must carry an `edition` tag that matches its stack's `edition`. In this repository that collapses to `edition = base` for every resource, because only Base Edition stacks exist in the tree. |
| 4 | Budget guard | Azure Policy, Deny effect, at subscription scope + Azure budget alert at €500 | Denies a named list of expensive SKUs and services, and alerts on the hard €-cap. See the named list below. |

**Budget guard — named deny list** (lives in `04-governance-enterprise-layer.md`):

- Azure Firewall (any SKU)
- Front Door Premium
- VPN Gateway (any SKU above Basic)
- DNS Private Resolver
- DDoS Network Protection
- Azure Managed Grafana
- Microsoft Sentinel (any Log Analytics solution SKU for Sentinel)
- Microsoft Fabric capacity
- PostgreSQL Flexible Server General Purpose and higher with `HighAvailability.Mode = ZoneRedundant`
- Storage account `account_replication_type` `RA-GZRS` at any resource group other than the state account's
- Azure Managed Redis

The Deny on `tags.profile == "enterprise"` is removed — with no Enterprise Edition stacks in the tree, there is no tag-shaped category to deny.

**Budget guard exemption.** A time-boxed exemption is available for spikes and for the first Enterprise Edition component a customer needs: an Azure Policy exemption resource scoped to a single resource group, with a mandatory expiry date, a reason field, and the requester's name. The exemption grants a temporary window without removing the subscription-level guard.

**Prod-grade `require-*` policies.** Zone-redundant SKUs, geo-redundant PostgreSQL backup, 35-day retention and delete locks on data resources are assigned at the scope that has the requirement — in this project today, the prod resource group; after a subscription split, the prod subscription. They are not keyed on an edition tag. In Base Edition the effect is **Audit**, not Deny: Base Edition prod is deliberately single-zone and Burstable, so denying non-compliant resources there would block intended configuration. When an environment's `settings` adopt the requirement (for example `postgres.ha_mode = "ZoneRedundant"` and `aks.zones = [1,2,3]`), the policy assignment for that resource group is switched to effect **Deny**, enforcing the requirement rather than auditing it. `env.hcl` is the single place that drives the effect: a settings value is the signal that the environment has committed to the requirement.

*Why: the real risk is "an engineer creates an expensive resource", and the guard that stops it should be shaped the same way.*

### 9. Subscriptions and Terraform state

| Layer | Base Edition | Enterprise Edition |
| --- | --- | --- |
| Subscriptions | One subscription. Each environment (hub, dev, prod) is a set of resource groups. | One subscription per environment: sub-hub, sub-dev, sub-qa, sub-prod, under the management groups. |
| State accounts | One state account. One container per environment: `tfstate-hub`, `tfstate-dev`, `tfstate-prod`. Each container ACL grants only that environment's pipeline identity. | One state account per environment subscription. `_global` and the hub stacks keep their state in sub-hub (the platform owner's). Each environment's pipeline identity can read and write only its own state. |
| Variables | Every `env.hcl` declares its own `subscription_id`, `state_account` and `state_container`, read from per-environment variables (`ARM_SUBSCRIPTION_ID_HUB`/`_DEV`/`_PROD`, `ARM_STATE_ACCOUNT_HUB`/`_DEV`/`_PROD`). In Base Edition every `ARM_SUBSCRIPTION_ID_*` holds the same ID. Moving an environment to its own subscription changes values only, never code or workflows. | Same variables, different values per environment. |
| Bootstrap | `docs/architecture/bootstrap.md` covers the single Base Edition state account. | Enterprise Edition playbook adds one bootstrap per subscription (`terraform/bootstrap/<env>/`) and a state-move step: copy that environment's container to the new account, then change the values in its `env.hcl`. |
| State account hardening | Versioning on, 30-day soft delete, Entra-only auth, private access, delete lock. Enforced by policy. | Same, applied per subscription at bootstrap. |

The split follows CAF's platform-vs-application landing-zone boundary: `_global` and the hub are the platform landing zone; each environment is an application landing zone with its own state. Isolation follows the subscription boundary, so each state account's blast radius matches its subscription's blast radius.

*Why: a per-environment variable costs nothing in Base Edition and removes a class of rewrite on the Enterprise split.*

### 10. Only Base Edition is built

Only Base Edition modules and stacks are written and tested. The goal is to deliver Base Edition as quickly as possible. Enterprise Edition stays as detailed documentation in this repository, and its modules are built only when a real customer needs them.

The reason: without a customer's specification (region, compliance regime, SLA, traffic, on-premises connectivity, budget), Enterprise Edition modules would be guesses that a real customer would likely change, so building them now would be wasted effort — and worse, it would anchor a future customer's discussion to the wrong shape.

Consequences:

- No Enterprise Edition modules, stacks, stack folders or test fixtures appear in `terraform/`. `19-portfolio-delivery-plan.md` does not list any Enterprise Edition module work.
- **The proof of "no redesign" moves into the Base Edition modules.** Every seam an Enterprise Edition component needs is part of a Base Edition module and is tested there with `terraform test` (plan only, mock provider):
  - subnet reservations (`AzureFirewallSubnet`, `GatewaySubnet`, resolver inbound/outbound subnets)
  - route tables and module variables such as `outbound_type` and `firewall_private_ip`
  - origin-lock inputs on the edge module (`X-Azure-FDID` ACL, `AzureFrontDoor.Backend` NSG)
  - `ddos_protection_plan_id`
  - per-environment `subscription_id`, `state_account` and `state_container` variables
- **The upgrade settings from point 4 also get tests.** Each Base Edition module is tested with its Base Edition values **and** with its Enterprise Edition values — for example `zones = [1,2,3]`, `account_replication_type = "ZRS"`, an HA-capable PostgreSQL SKU — so the upgrade path is proven at plan time without any Enterprise Edition module.
- Each Enterprise Edition component's documentation is detailed enough to build its module without redesigning anything: a module interface spec (inputs, outputs, dependencies), where its stack sits in the tree, its plug-in effects on Base Edition, the `env.hcl` lines that enable it, the policies it needs, its cost and a test plan. The per-component playbook lives in `docs/architecture/enterprise-components.md` (renamed from `enterprise-rollout.md`).
- With no Enterprise Edition stacks in the tree, guards 3 and 4 of ADR 0001 no longer have an Enterprise-edition target to deny. Guard 3 is reshaped to check the `edition` tag matches the stack; guard 4 is replaced by the budget guard (see point 8).

*Why: an unbuilt Enterprise Edition module proves nothing a seam test cannot prove.*

## `env.hcl` example — dev and prod

Both environments carry `edition = base`; both run in the same subscription in this project (same `ARM_SUBSCRIPTION_ID_*` value); the shape is ready for the Enterprise Edition subscription split without code changes.

```hcl
# terraform/live/dev/env.hcl
locals {
  env             = "dev"
  edition         = "base"
  subscription_id = get_env("ARM_SUBSCRIPTION_ID_DEV")
  state_account   = get_env("ARM_STATE_ACCOUNT_DEV")
  state_container = "tfstate-dev"

  stacks = ["network", "aks", "postgres", "acr", "keyvault", "edge"]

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
# terraform/live/prod/env.hcl — same stacks, upgraded Base Edition settings
locals {
  env             = "prod"
  edition         = "base"
  subscription_id = get_env("ARM_SUBSCRIPTION_ID_PROD")
  state_account   = get_env("ARM_STATE_ACCOUNT_PROD")
  state_container = "tfstate-prod"

  stacks = ["network", "aks", "postgres", "acr", "keyvault", "edge"]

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
      prod_media_redundancy = "RA-GZRS"
    }
    network = {
      firewall_private_ip     = null
      ddos_protection_plan_id = null
    }
  }
}
```

When a customer adds, say, Azure Firewall, the prod `env.hcl` grows one line in `stacks` (`"firewall"`), the Firewall stack sets `firewall_private_ip` on the network module and the AKS module's `outbound_type` flips to `userDefinedRouting`. That last change is an in-place `az aks update` (see the register); expect brief connection disruption and a new egress IP, and update any system that allowlists the egress IP.

## Alternatives rejected

**A single global switch for all environments.** Rejected. A single profile value cannot express different settings in different environments — dev and prod differ in zones, SKU and HA mode inside the same subscription. Any per-environment sizing becomes a workaround layered on the switch.

**Build every Enterprise Edition module now (the ADR 0001 model).** Rejected. Without a customer's specification, each module is a guess that a real customer would likely change. The effort is wasted twice: once to write, once to redo. Worse, a built-but-unapplied module anchors future customer discussions to the wrong shape. The seam tests inside Base Edition modules prove the risky *interfaces* without the cost of maintaining a speculative implementation.

**Build only the riskiest Enterprise Edition modules now** (e.g. Azure Firewall, Front Door Premium). Rejected. "Riskiest" without a customer context is still a guess, and the marginal proof from a built-but-unapplied module is small vs. the cost of keeping it in sync as the rest of the design evolves. Seam tests already prove that the module interfaces (`outbound_type`, `firewall_private_ip`, origin-lock inputs, `ddos_protection_plan_id`) hold.

**Keep ADR 0001 but rename "Demo" to "Base" everywhere.** Rejected. The problem is not vocabulary; it is that the model is anchored on a global switch (`profile`) and a tag that denies an impossible situation. A rename would not fix the per-environment sizing problem, the one-shot flip, or the mismatch between `tags.profile = enterprise` and the resources that actually exist in the tree.

## Consequences

### Positive

- Cleaner terminology — "Base Edition" names what we actually deliver.
- `env.hcl` holds both knobs, so per-environment sizing is first-class.
- The subscription split becomes a value change, not a code change.
- CI guards reduce to stack list + edition tag match + budget guard. No tag-shaped guard protecting against an empty category.
- No wasted effort on speculative Enterprise Edition modules.
- The "no redesign" claim is proved by seam tests in Base Edition modules and by Base Edition modules tested with Enterprise Edition values — proof that executes, not proof that waits.

### Negative

- Enterprise Edition stays unproven until a customer needs it. Seam tests prove the *interfaces* but not the *integration*.
- `enterprise-rollout.md` is replaced by per-component documentation that must be kept current.
- Guards 3 and 4 of ADR 0001 lose their tag anchor and must be redesigned (see point 8).
- One more layer of per-environment variables (`ARM_SUBSCRIPTION_ID_*`, `ARM_STATE_ACCOUNT_*`); every `env.hcl` reads them.

### Risk and mitigation

The main risk is Enterprise Edition integration risk — a seam that looks right at plan time but breaks when the real Azure resource is created. Three mitigations:

1. Seam tests on every Base Edition module (point 10) prove the interface variables exist and the plan is valid.
2. Base Edition module tests run with Enterprise Edition values (`zones = [1,2,3]`, `account_replication_type = "ZRS"`, an HA-capable PostgreSQL SKU), so the upgraded path is proven at plan time.
3. Each Enterprise Edition component's documentation includes a module interface spec, plug-in effects, policies, cost and a test plan, so writing the module later is mechanical.

The register in [`enterprise-components.md`](../architecture/enterprise-components.md#creation-time-decision-register) records every creation-time-fixed decision, whether Base Edition picks the compatible option, and the "fix" for each row where it does not.

## Real-Azure spikes and open follow-ups

Seams whose failure would be expensive to discover late. Spike 1 is settled; spike 2 is a required open follow-up; spike 3 remains optional.

1. **AKS `outbound_type` transition.** ~~Not needed: settled by Microsoft Learn.~~ Microsoft Learn explicitly states "You can now update the outboundType after cluster creation", and the BYO VNet table confirms `userAssignedNATGateway` → `userDefinedRouting` = Supported in-place via `az aks update`. See register row 4 and [the egress outbound type docs](https://learn.microsoft.com/en-us/azure/aks/egress-outboundtype).

2. **PostgreSQL SKU and HA upgrade path.** Open follow-up — answer required before the PostgreSQL module is written.
   - **Trigger:** first phase 1 session after the Azure subscription is set up, and before the PostgreSQL module is written (phase 4).
   - **Question:** is Burstable → General Purpose → zone-redundant HA an in-place change (a tier-upgrade API call on the existing server), or a restore to a new server (`create_mode = "PointInTimeRestore"`)?
   - **Effect if in-place:** Base Edition prod can start on Burstable and be upgraded to GP + HA without a restore window. The Enterprise Edition playbook records a tier-upgrade step.
   - **Effect if new server restore:** Base Edition prod must decide its SKU at creation time; starting on Burstable locks in a future planned restore window to reach GP + HA. The Enterprise Edition playbook must include a PITR restore step with downtime planning.
   - Register rows 10 and 11 remain `unclear` until this question is answered. Do not pick an answer before the spike runs.
   - Cost estimate: two Flexible Servers for one hour, ~€0.20.

3. **Front Door Premium → Application Gateway for Containers with `X-Azure-FDID` origin lock.** Create both, wire the header-based origin lock, and verify AGC's access-control-list shape accepts it. Confirms the ACL interface before anyone writes the `edge` module's `origin_lock` inputs. Cost: Front Door Premium + AGC for one hour, ~€3. Optional — the engineer decides whether to run it.

Spike results feed back into this ADR as dated notes before it is accepted, or into the register as `verified` entries after it is.

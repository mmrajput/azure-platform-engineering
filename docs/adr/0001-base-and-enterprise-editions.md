# ADR 0001 — Base Edition and Enterprise Edition

- **Status:** Accepted
- **Decided by:** Mahmood Rajput, 2026-12-07
- **Applies to:** every layer — governance, network, IaC layout, deployment control, testing, workload contract, security, observability, storage/DR, cost, delivery plan, bootstrap, enterprise components.

Revised 2026-12-07.
Revised 2026-12-08: wording shortened; decision unchanged.
Revised 2026-12-09: wording; decision unchanged.
Revised 2026-12-22: shortened to Decision and Consequences. The `env.hcl` example is in [`06-deployment-control.md`](../architecture/06-deployment-control.md), the PostgreSQL spike is [SA-02](../review/spikes/SA-02.md), and the budget deny list is in [`04-governance-enterprise-layer.md`](../architecture/04-governance-enterprise-layer.md); decision unchanged.
Revised 2026-12-31: module `edge` renamed `ingress`; wording only, decision unchanged.
Revised 2026-12-31 (point 9): the earlier claim that the later subscription split "changes values and never code or workflows" was too broad. It holds for environment units only, once the `azurerm.hub` provider exists, because spoke network units create hub resources and one provider reaches one subscription. `_global/foundation` creates resource groups and Key Vaults for every environment, so it must be split into one unit per subscription, and an environment that is already running must be rebuilt or its resources moved. The decision (one subscription in Base Edition) does not change.
Revised 2026-12-31 (point 8): [ADR 0021](0021-prod-postgresql-general-purpose.md) changes Base Edition prod PostgreSQL to General Purpose with zone-redundant HA. The prod PostgreSQL `require-*` policies are therefore **Deny**, not Audit, and "Base Edition prod is deliberately single-zone and Burstable" no longer holds for PostgreSQL. The budget guard has one permanent scope exclusion for that resource group, in addition to the time-boxed exemption.

## Decision

The platform uses a **two-Edition** model. In every doc, heading, table and diagram write exactly **Base Edition** and **Enterprise Edition**, capitalized, with no short forms. Only the tag values in code and config are lowercase.

1. **Two editions, set by tag, never changed.** Every stack and resource carries `edition = base` or `edition = enterprise`. The label never changes on a resource. There is no third edition and no "mode". A single global switch was rejected because dev and prod differ in zones, SKU and HA mode inside the same subscription, and a global value cannot express that.
2. **Base Edition is always deployed.** It is a small but faithful slice of the full design that proves the architecture, workflows and repository structure on the €500 sandbox budget. It is the deliverable, not a throwaway prototype.
3. **Enterprise Edition components are additional stacks.** Examples: Azure Firewall, VPN Gateway, DNS Private Resolver, DDoS Network Protection, Front Door Premium + WAF, Azure Managed Redis, Microsoft Sentinel, the DR region, the QA environment, the data platform, Azure Managed Grafana, automated remediation, Azure Arc, air-gapped delivery, the GPU node pool. A real customer requirement triggers one, as a new module and stack, enabled by one line in the environment's `env.hcl` stack list.
4. **Upgrades inside Base Edition are settings, not components.** Zones, SKU and tier, PostgreSQL HA mode, storage redundancy, AKS tier, spot versus on-demand, retention and customer-managed keys are module variables set per environment in `env.hcl`. Values are named by the requirement (`zones = [1,2,3]`), never by "enterprise".
5. **Two mechanisms in each `env.hcl`:** `stacks` (which stacks run in this environment) and `settings` (how big and resilient the Base Edition components are).
6. **Creation-time decisions.** If a choice cannot change after creation, Base Edition picks the Enterprise Edition-compatible option whenever it costs nothing. Examples: CIDR plan and subnet reservations (`AzureFirewallSubnet`, `GatewaySubnet`, resolver subnets), AKS network plugin and API access mode, PostgreSQL private access, identity and RBAC scopes, naming, and the subscription and state layout in point 9. When the compatible option costs money (`zones = [1,2,3]` on AKS, zone-redundant PostgreSQL HA, RA-GZRS), it stays a variable and the [creation-time register](../architecture/enterprise-components.md#creation-time-decision-register) records that changing it needs a rebuild.
7. **Plug-in effects.** Some Enterprise Edition components change Base Edition components when added, and each component's documentation records the effect. Azure Firewall changes the AKS `outbound_type` from `userAssignedNATGateway` to `userDefinedRouting`, an in-place `az aks update` with brief disruption and a new egress IP. Front Door Premium + WAF needs an origin lock on Application Gateway for Containers (`X-Azure-FDID`) and an NSG rule for `AzureFrontDoor.Backend`.
8. **Guards:**

   | # | Guard | Where | What it stops |
   | --- | --- | --- | --- |
   | 1 | Stack list | `env.hcl.stacks`, `scripts/check-units.sh`, a Conftest rule on the plan | A stack not listed for an environment cannot be planned or applied. |
   | 2 | CI mismatch | `scripts/check-units.sh` | A listed stack that does not exist on disk fails the PR. |
   | 3 | Edition tag match | `policy/edition.rego` on plan JSON | Every resource carries an `edition` tag that matches its stack. In this repository that is `edition = base` everywhere. |
   | 4 | Budget guard | Azure Policy Deny at subscription scope, plus a budget alert | Denies a named list of expensive SKUs and services (list in doc 04) and alerts on the hard cap. |

   A time-boxed exemption (one resource group, mandatory expiry, reason and requester) covers spikes and a customer's first Enterprise Edition component. Prod-grade `require-*` policies (zone-redundant SKUs, geo-redundant PostgreSQL backup, 35-day retention, delete locks) are assigned at the scope that has the requirement, not keyed on an edition tag. In Base Edition their effect is **Audit**, because Base Edition prod is deliberately single-zone and Burstable. When an environment's `settings` adopt the requirement (`postgres.ha_mode = "ZoneRedundant"`, `aks.zones = [1,2,3]`), that resource group's assignment switches to **Deny**. The `env.hcl` value is the only signal.
9. **Subscriptions and state.** Base Edition uses one subscription, with each environment a set of resource groups, and one state account with a container per environment (`tfstate-hub`, `tfstate-dev`, `tfstate-prod`), each granting only that environment's pipeline identity. Enterprise Edition uses one subscription and one state account per environment under the management groups. Every `env.hcl` reads its own `subscription_id`, `state_account` and `state_container` from per-environment variables (`ARM_SUBSCRIPTION_ID_HUB`/`_DEV`/`_PROD`, `ARM_STATE_ACCOUNT_*`). In Base Edition they all hold the same subscription ID. For an environment unit the later split changes values only, because a second provider (`azurerm.hub`) for hub resources is already in place; `_global/foundation` must be split into one unit per subscription, and a running environment must be rebuilt or its resources moved. The state account has versioning, 30-day soft delete, Entra-only auth, private access and a delete lock, enforced by policy. This follows the Cloud Adoption Framework (CAF) split: `_global` and the hub are the platform landing zone, and each environment is an application landing zone with its own state.
10. **Only Base Edition is built.** Without a customer's specification (region, compliance, SLA, traffic, on-premises connectivity, budget), an Enterprise Edition module is a guess that would likely be redone and would anchor a customer discussion to the wrong shape. Enterprise Edition stays as documentation, and the proof of "no redesign" moves into Base Edition tests (see Consequences). Building every module now was rejected as wasted twice over. Building only the riskiest ones (Azure Firewall, Front Door Premium) was rejected because "riskiest" is still a guess without a customer, and seam tests already prove their interfaces.

## Consequences

**Repository**

- No Enterprise Edition modules, stacks, stack folders or test fixtures appear in `terraform/`, and `19-delivery-plan.md` lists no Enterprise Edition module work.
- Every seam an Enterprise Edition component needs lives in a Base Edition module and is tested with `terraform test` (plan only, mock provider): subnet reservations, route tables and `outbound_type` and `firewall_private_ip`, origin-lock inputs on the ingress module, `ddos_protection_plan_id`, and the per-environment `subscription_id`, `state_account` and `state_container` variables.
- Each Base Edition module is also tested with Enterprise Edition values (`zones = [1,2,3]`, `account_replication_type = "ZRS"`, an HA-capable PostgreSQL SKU), so the upgrade path is proven at plan time.
- Each Enterprise Edition component's documentation in `enterprise-components.md` has a module interface spec, its place in the tree, plug-in effects, `env.hcl` lines, policies, cost and a test plan, so writing the module later is mechanical.
- CI guards shrink to stack list, edition tag match and budget guard.

**Positive:** "Base Edition" names what the platform delivers; per-environment sizing is first-class; the subscription split is a value change; no effort goes into speculative modules; the "no redesign" claim rests on proof that executes.

**Negative:** Enterprise Edition stays unproven until a customer needs it, because seam tests prove interfaces but not integration. Every `env.hcl` reads one more layer of per-environment variables.

**Risk:** a seam that plans cleanly but breaks when the real Azure resource is created. It is mitigated by the seam tests, the tests with Enterprise Edition values, and the per-component documentation.

**Open spikes:**

- PostgreSQL tier and HA upgrade path (in place or restore to a new server): [SA-02](../review/spikes/SA-02.md). It must run before the PostgreSQL module is written, and register rows 10 and 11 stay `unclear` until then.
- Optional: Front Door Premium to Application Gateway for Containers with the `X-Azure-FDID` origin lock, to confirm the access-control-list shape before the `ingress` module's `origin_lock` inputs are written (about €3 for one hour). The engineer decides whether to run it.

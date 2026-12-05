# ADR 0001 — Enterprise modules live in the repository, never deployed

- **Status:** Accepted
- **Decided by:** Platform engineer, 2026-12-03
- **Applies to:** L1 (policy baseline), L2 (network module variables), L4 (folder tree, guards, check-units), L6 (deployment control), L7–L10 (per-component Enterprise modules)

## Decision

Every Enterprise component in [`01-overview.md`](../architecture/01-overview.md) — Azure Firewall, DDoS, VPN Gateway, DNS Private Resolver, Front Door, zone redundancy, Managed Redis, regional DR (`hub-dr`, `prod-dr`), the data platform, the rest — gets a Terraform module in `terraform/modules/<name>/`, a stack folder in `terraform/live/` and an entry in `terraform/live/_profiles/enterprise.hcl`. CI runs the same checks as for Demo modules (`fmt`, `validate`, `tflint`, `checkov`, `terraform test` with `mock_provider "azurerm"`, Conftest). **None of them is ever applied to this subscription.** Making the platform Enterprise means plugging them in through the profile, not writing new code.

Docs say "**validated, never deployed**" — mock-provider tests do not prove Azure accepts the apply (quotas, SKU availability, service limits). A one-off validation deploy of the highest-risk components is tracked as L11-02.

The clearest interview answer: *"Every Enterprise component is in the tree with tests and a stack folder, tagged `profile = enterprise`. The Demo never applies them. Switching a Demo subscription to Enterprise is a profile flip, not a rewrite — operational procedure in `enterprise-rollout.md`."*

## Guards

Every Enterprise stack carries the existing `profile = enterprise` tag — no new tag is introduced. Four independent guards each stop an accidental Enterprise deployment on its own.

| # | Guard | Where it lives | What it stops |
| --- | --- | --- | --- |
| 1 | `demo.hcl` never lists an Enterprise stack | `terraform/live/_profiles/demo.hcl` | Every stack's `exclude` block reads `include.root.locals.enabled`; an unlisted stack refuses `plan` and `apply`. `destroy` stays allowed so teardown can reach a previously-deployed stack. |
| 2 | `check-units.sh` fails CI | `scripts/check-units.sh`, on every PR touching `terraform/live` | Fails the PR when a Demo list names an Enterprise-tagged stack or an unlisted stack still has resources in state. |
| 3 | Conftest `policy/profile.rego` fails the plan | Run against every stack's plan JSON | Fails the PR if a Demo plan contains any resource change with `tags.profile == "enterprise"`. Independent of the deployment list. |
| 4 | Azure Policy, effect Deny, at the Demo subscription scope | `_global/governance` | Rejects any resource creation with tag `profile = enterprise`, even if every repository check is bypassed. Last line of defence. |

**Interaction with the mg-prod rules in [`04-governance-enterprise-layer.md`](../architecture/04-governance-enterprise-layer.md):** the mg-prod rules *target* `profile = enterprise` resources (require zone-redundant SKUs, geo-redundant backup, 35-day retention). Guard 4 *rejects creation of* that tag in the Demo subscription, so it fires first and the mg-prod rules never match. For an Enterprise customer, guard 4 is unassigned (or scoped to non-prod only) and the mg-prod rules then enforce the prod-grade SKUs.

## Seams the Demo must already have

For each Enterprise module, the Demo keeps a seam so the plug-in is an extension, not a redesign. Every seam is a subnet reservation, a route table or a module-input default; none adds Demo running cost.

| Enterprise module | Seam in the Demo | Enterprise plug-in |
| --- | --- | --- |
| Azure Firewall | Hub VNet reserves `AzureFirewallSubnet`; spoke `network` carries a node-subnet route table; `network` takes `outbound_type` and `firewall_private_ip` | Add `hub/firewall`; flip `outbound_type = userDefinedRouting`. AKS `outboundType` is fixed at creation — **cluster rebuilt from code** (fine here). |
| VPN Gateway | Hub VNet reserves `GatewaySubnet`; spoke peerings carry `use_remote_gateways` behind a flag (false in Demo) | Add `hub/vpn`; flip the flag. |
| DNS Private Resolver | Hub VNet reserves `snet-resolver-inbound` and `snet-resolver-outbound` with subnet delegations | Add `hub/dns-resolver`. |
| DDoS Network Protection | Hub VNet module takes `ddos_protection_plan_id` (null in Demo) | Add `hub/ddos`; pass its plan ID through dependencies. |
| Front Door Premium | AGC module exposes its internal LB ID; spoke `network` has NSG rules behind `front_door_only` that restricts inbound to `AzureFrontDoor.Backend` | Add `prod/frontdoor`; flip `front_door_only = true`. |
| Zone redundancy | PostgreSQL, AKS and Managed Redis modules take `zones` as a list (single-element in Demo); storage modules take `redundancy` (LRS in Demo) | Enterprise profile sets `zones = [1,2,3]` and `redundancy = "ZRS"`. **AKS and PostgreSQL zone-redundant HA are fixed at creation — resources rebuilt from code.** |
| Regional DR | `hub-dr/` and `prod-dr/` folders tagged Enterprise, same shape as hub and prod (see [`13-storage-backup-dr.md`](../architecture/13-storage-backup-dr.md)) | Enterprise profile lists them; built under the gated workflow. |

The operational procedure to switch a Demo subscription over to the Enterprise profile lives in [`enterprise-rollout.md`](../architecture/enterprise-rollout.md); this ADR does not duplicate it.

## Consequences

- **Code impact (over later layers):** module and stack folders are created in the layer that first needs each, each with its `tests/` and (where apply-side coverage is wanted) `tests-integration/`. `check-units.sh` and `policy/profile.rego` land in phase 1a; the subscription-scope Deny in phase 2.
- **Budget:** €0. Demo seams add no Azure cost; CI runs on free public-repo minutes.

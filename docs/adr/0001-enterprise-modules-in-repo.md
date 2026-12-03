# ADR 0001 — Enterprise modules live in the repository, never deployed

- **Status:** Accepted
- **Decided by:** engineer, 2026-12-03
- **Applies to:** L1 (policy baseline), L2 (network module variables), L4 (folder tree, guards, check-units), L6 (deployment control), L7–L10 (per-component Enterprise modules)

## Decision

Every Enterprise component in the catalog of [`01-overview.md`](../architecture/01-overview.md) — Azure Firewall, DDoS Network Protection, VPN Gateway, DNS Private Resolver, Front Door, zone redundancy, Azure Managed Redis, regional DR (`hub-dr`, `prod-dr`), the data platform and the others — gets:

1. A Terraform module in `terraform/modules/<name>/` with the same shape as a Demo module (inputs, outputs, `tests/`, `tests-integration/`).
2. A stack folder in `terraform/live/` at a documented place in the tree.
3. An entry in `terraform/live/_profiles/enterprise.hcl`, which lists the Enterprise stacks and their sizing.

**These modules and stacks stay in the repository and are never deployed to this subscription.** Making the platform Enterprise means plugging them in through the profile, not writing new code. CI runs the same checks as for Demo modules (`fmt`, `validate`, `tflint`, `checkov`, `terraform test` with `mock_provider "azurerm"`, Conftest on the mocked plan). Docs say **"validated, never deployed"** — the mock-provider tests do not prove that Azure accepts the apply (quotas, SKU availability, service limits). A single one-off validation deploy of the highest-risk Enterprise components is a separate option, tracked as L11 finding `L11-02`.

## Guards

Every Enterprise stack and module is marked Enterprise in its header, and every resource it creates carries the existing `profile` tag with value `enterprise`. **No new tag is introduced.** Four independent guards stop an accidental Enterprise deployment; each works on its own.

| # | Guard | Where it lives | What it stops |
| --- | --- | --- | --- |
| 1 | `demo.hcl` never lists an Enterprise stack | `terraform/live/_profiles/demo.hcl` | Every stack's `exclude` block reads `include.root.locals.enabled`; an unlisted stack refuses `plan` and `apply`. `destroy` stays allowed so teardown can reach a previously-deployed stack. |
| 2 | `check-units.sh` fails CI | `scripts/check-units.sh`, on every PR touching `terraform/live` | Fails the PR when a Demo deployment list names an Enterprise-tagged stack or when an unlisted stack still has resources in state. |
| 3 | Conftest `policy/profile.rego` fails the plan | Run against every stack's plan JSON | Fails the PR if a Demo plan contains any resource change with `tags.profile == "enterprise"`. Independent of the deployment list. |
| 4 | Azure Policy, effect Deny, assigned to the Demo subscription | `_global/governance` | Rejects any resource creation with tag `profile = enterprise`, even if every repository check is bypassed. Last line of defence. |

**Interaction with the existing `profile = enterprise` rules in [`04-governance-enterprise-layer.md`](../architecture/04-governance-enterprise-layer.md):** the mg-prod rules *target* resources tagged `profile = enterprise` (require zone-redundant SKUs, geo-redundant backup, 35-day retention). Guard 4 *rejects creation of* that tag in the Demo subscription, so it fires first and the mg-prod rules never match. For an Enterprise customer, guard 4 is unassigned (or scoped only to non-prod subscriptions) and the mg-prod rules then enforce the prod-grade SKUs.

## Seams the Demo must already have

For each Enterprise module, the Demo keeps a seam so the Enterprise plug-in is an extension, not a redesign. Every seam is a subnet reservation, a route table, or a module input default; none adds running cost in the Demo.

| Enterprise module | Seam in the Demo | Enterprise plug-in |
| --- | --- | --- |
| Azure Firewall | Hub VNet reserves `AzureFirewallSubnet`; spoke `network` stacks carry a route table attached to node subnets; `network` module takes `outbound_type` and `firewall_private_ip` | Add `hub/firewall`; flip `outbound_type = userDefinedRouting`. AKS `outboundType` is fixed at cluster creation — **cluster is rebuilt from code** (fine for this platform). |
| VPN Gateway | Hub VNet reserves `GatewaySubnet`; spoke peerings carry `use_remote_gateways` behind a flag (false in Demo) | Add `hub/vpn`; flip the flag. |
| DNS Private Resolver | Hub VNet reserves `snet-resolver-inbound` and `snet-resolver-outbound` with subnet delegations | Add `hub/dns-resolver`. |
| DDoS Network Protection | Hub VNet module takes `ddos_protection_plan_id` (null in Demo) | Add `hub/ddos`; pass its plan ID through dependencies. |
| Front Door Premium | AGC module exposes its internal LB ID; spoke `network` has NSG rules behind a `front_door_only` flag that restricts inbound to the `AzureFrontDoor.Backend` service tag | Add `prod/frontdoor`; flip `front_door_only = true`. |
| Zone redundancy | PostgreSQL, AKS and Managed Redis modules take `zones` as a list (single-element in Demo); storage modules take `redundancy` (LRS in Demo) | Enterprise profile sets `zones = [1,2,3]` and `redundancy = "ZRS"`. **AKS zones and PostgreSQL zone-redundant HA are both fixed at creation — resources rebuilt from code** (fine for this platform). |
| Regional DR | `hub-dr/` and `prod-dr/` folders tagged Enterprise, same shape as hub and prod (see [`13-storage-backup-dr.md`](../architecture/13-storage-backup-dr.md)) | Enterprise profile lists them; built with `run --all apply` under the gated workflow. |

The operational procedure to switch a Demo subscription over to the Enterprise profile lives in [`enterprise-rollout.md`](../architecture/enterprise-rollout.md); this ADR does not duplicate it.

## Consequences

- Reviewers can see every Enterprise component in the tree, exactly where it will plug in.
- Code impact (not in this session): module and stack folders are created in later layers with their tests.
- Budget: €0. Demo seams add no Azure cost; CI runs on free public-repo minutes.

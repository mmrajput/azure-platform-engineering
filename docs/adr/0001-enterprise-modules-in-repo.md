# ADR 0001 — Enterprise modules live in the repository, never deployed

- **Status:** Accepted
- **Decided by:** engineer, 2026-12-03
- **Supersedes:** the "Enterprise components have no folders, no modules, no profile" wording in `01-overview.md`, `05-iac-terragrunt.md`, `06-deployment-control.md` and `20-kickoff-prompt.md`
- **Applies to:** L1 (policy baseline), L2 (network module variables), L4 (folder tree, guards, check-units), L6 (deployment control), L7–L10 (per-component Enterprise modules)

## Context

The design calls the Demo a *blueprint of the Enterprise design*: the same architecture, the same code paths and the same patterns, at a size one engineer can run on a personal budget ([`01-overview.md`](../architecture/01-overview.md)). It must grow into the Enterprise version by extension (a profile, variables, added stacks), not by redesign.

The earlier wording went the opposite way: "Enterprise components are never deployed: no stack folders, no modules, no profile for them" ([`20-kickoff-prompt.md`](../architecture/20-kickoff-prompt.md)). That breaks the blueprint claim in two ways:

1. **An extension today is a redesign tomorrow.** Without a module, a stack folder and an `enterprise.hcl` profile, the step from Demo to Enterprise is "write six modules, lay out the tree, write a profile" — a rewrite, not a plug-in.
2. **The guardrails have nothing to grip on.** Policy rules written for `profile = enterprise` tags are code with no path to run. Reviewers cannot see the Enterprise design in the tree; they must take the docs' word for it.

## Decision

Every Enterprise component in the catalog of [`01-overview.md`](../architecture/01-overview.md) — Azure Firewall, DDoS Network Protection, VPN Gateway, DNS Private Resolver, Front Door, zone redundancy, Azure Managed Redis, regional DR (`hub-dr`, `prod-dr`), the data platform and the others — gets:

1. A real Terraform module in `terraform/modules/<name>/` with the same shape as a Demo module (inputs, outputs, `tests/`, `tests-integration/`).
2. A stack folder in `terraform/live/` at a documented place in the tree.
3. An `enterprise.hcl` profile in `terraform/live/_profiles/` that lists the Enterprise stacks and their sizing.

**These modules and stacks stay in the repository and are never deployed to this subscription.** Making the platform Enterprise means plugging them in through the profile, not writing new code.

### The Enterprise tag is the guard

Every Enterprise stack and module is marked Enterprise in its header, and every resource it creates carries the existing `profile` tag with value `enterprise`. **No new tag is introduced.** On top of the tag, four independent guards are designed so an Enterprise component cannot be deployed by accident. Each guard works on its own; together they are defence in depth.

| # | Guard | Where it lives | What it stops | Bypass risk |
| --- | --- | --- | --- | --- |
| 1 | `demo.hcl` never lists an Enterprise stack | `terraform/live/_profiles/demo.hcl` | Every stack's `exclude` block reads `include.root.locals.enabled`. If a stack is not listed in `demo.hcl`, its `plan` and `apply` are blocked. `destroy` stays allowed so teardown can reach a previously-deployed stack. | Low: a profile edit is visible in the PR. Caught by guard 2 if the engineer removes an `exclude` block. |
| 2 | `check-units.sh` fails CI | `scripts/check-units.sh`, run on every PR touching `terraform/live` | Fails the PR when any Demo deployment list names a stack marked `Enterprise` in its folder, or when an unlisted stack has resources in state. | Low: a CI-level bypass requires editing the workflow, also visible in the PR. |
| 3 | Conftest rule fails any Demo plan with `profile = enterprise` | `policy/profile.rego`, run against every plan's JSON | Fails the PR if a Demo plan contains any resource change with `tags.profile == "enterprise"`. Independent of the deployment list. | Low: requires editing the Rego rule, visible in the PR. |
| 4 | Azure Policy, effect Deny, assigned to the subscription | `_global/governance`, assignment scope = the single Demo subscription | Rejects any resource creation with tag `profile = enterprise`, even if every repository check is bypassed. This is the last line of defence. | Very low: requires portal-level removal of the assignment by an identity with policy-write rights (the engineer or a break-glass account). |

**Interaction with the existing `profile = enterprise` rules in [`04-governance-enterprise-layer.md`](../architecture/04-governance-enterprise-layer.md):** the mg-prod rules *target* resources tagged `profile = enterprise` (require zone-redundant SKUs, geo-redundant backup, 35-day retention). Guard 4 *rejects creation of* any resource with that tag in the Demo subscription. For the Demo, guard 4 fires first, so the mg-prod rules never match. For an Enterprise customer, guard 4 would be unassigned (or scoped only to the non-prod subscriptions) so Enterprise resources can be created, and the mg-prod rules then enforce the prod-grade SKUs on them.

**How a real Enterprise customer removes guard 4:** the policy definition stays in `_global/governance`; its *assignment* at the Demo subscription scope is removed, typically by moving the subscription out of the single-sub layout into the Enterprise five-subscription layout where mg-prod carries the prod-grade rules. The removal is documented in the Enterprise rollout runbook.

### Proving code that is never deployed, at €0

On every PR, Enterprise modules get the same checks as Demo modules:

- `terraform fmt`, `terraform validate`, `tflint`, `checkov` (static).
- `terraform test` with a mock provider (`command = plan`, `mock_provider "azurerm" {}`) — the same pattern as Demo modules.
- Conftest against the Enterprise policy rules in `policy/`, run on the mocked plan output.

**What this does not prove:** that Azure accepts the apply in a real subscription. Specifically: quotas (Azure Firewall Premium throughput, Front Door SKU availability in the region), SKU availability in the region (DDoS Network Protection in paired regions, DNS Private Resolver endpoint limits), and service limits (Private DNS zones per subscription). The docs must say **"validated, never deployed"**, not "tested in Azure".

A single one-off validation deploy of the highest-risk Enterprise components — Azure Firewall, zone-redundant PostgreSQL, Front Door — is a separate option, out of scope for this ADR and recorded as L11 finding `L11-02`.

### Seams the Demo must already have

For each Enterprise module, the Demo keeps a seam so the Enterprise plug-in is an extension, not a redesign. The seam is cheap (expected €0) and already consistent with the current design:

| Enterprise module | Seam in the Demo | Enterprise plug-in |
| --- | --- | --- |
| Azure Firewall | Hub VNet reserves `AzureFirewallSubnet` CIDR (see [`03-networking.md`](../architecture/03-networking.md)); every spoke `network` stack has a route table attached to its node subnets; the `network` module takes `outbound_type` and `firewall_private_ip` as inputs | Add `hub/firewall` stack, flip `outbound_type = userDefinedRouting` in every spoke's `network.hcl`, remove the NAT Gateway. **Migration cost:** AKS `outboundType` is fixed at cluster creation — the AKS cluster is rebuilt from code. This is fine for this platform because clusters are routinely rebuilt; the docs must say "plug in = cluster rebuild" for this seam. |
| VPN Gateway | Hub VNet reserves `GatewaySubnet`; spoke peerings have `use_remote_gateways = true` set behind a flag that is false in Demo | Add `hub/vpn` stack; flip the spoke flag through the profile. **Cost:** €0 in Demo. |
| DNS Private Resolver | Hub VNet reserves `snet-resolver-inbound` and `snet-resolver-outbound` with subnet delegations | Add `hub/dns-resolver` stack. **Cost:** €0 in Demo. |
| DDoS Network Protection | Hub VNet module takes `ddos_protection_plan_id` as an input (null in Demo) | Add a DDoS plan resource to a new `hub/ddos` stack; pass its ID into every spoke `network` stack through a Terragrunt dependency. **Cost:** €0 in Demo. |
| Front Door Premium | AGC module exposes its internal LB ID as an output; the spoke `network` stack has NSG rules behind a flag `front_door_only` that restricts inbound to the `AzureFrontDoor.Backend` service tag | Add `prod/frontdoor` stack with Private Link to AGC's internal LB; flip `front_door_only = true`. **Cost:** €0 in Demo. |
| Zone redundancy | PostgreSQL, AKS and Managed Redis modules take `zones` as a list input (single-element in Demo); every storage account module takes `redundancy` ("LRS" default, "ZRS"/"RA-GZRS" in Enterprise) | Enterprise profile sets `zones = [1, 2, 3]` and `redundancy = "ZRS"`. **Migration cost:** AKS availability zones are fixed when a node pool is created — the cluster is rebuilt from code (same seam as Firewall). PostgreSQL zone-redundant HA cannot be enabled after creation — the server is rebuilt via geo-restore. Both count as "rebuild from code, fine for this platform". |
| Regional DR | Documented in [`13-storage-backup-dr.md`](../architecture/13-storage-backup-dr.md); the DR folders `hub-dr/` and `prod-dr/` are tagged Enterprise but kept in Git with their own `env.hcl` and the same stack shape as hub and prod | Enterprise profile lists them; the DR is built by running `terragrunt run --all apply` under the gated workflow. **Cost:** €0 in Demo. |

Each seam is a subnet reservation, a route table, or a module input default. None of them adds a running cost in the Demo.

## Options considered

- **A. Keep Enterprise out of the repo (the old design).** Lowest reading weight; cannot be reviewed; redesigns at the first Enterprise plug-in.
- **B. Enterprise modules in the repo with seams in the Demo, never deployed here (chosen).** Readable, testable at €0, true blueprint, plug-in is an extension.
- **C. Enterprise modules in a separate repository.** Keeps the Demo repo smaller but splits the design across two repositories and duplicates CI; the review burden is the same, with worse discoverability.

Option B is chosen.

## Consequences

- **Documentation:** doc 01 Enterprise paragraph, doc 05 "no folders" paragraph, doc 06 deployment-control paragraph and doc 20 "no stack folders, no modules, no profile" line are updated to match. The guards table is added to doc 06.
- **Code impact (not in this session):** Enterprise module and stack folders will be created in later layers along with their tests. This ADR is docs-only; the Terraform modules themselves are not written here.
- **Budget:** €0. The Demo seams add no Azure cost; CI jobs for the Enterprise modules run on GitHub-hosted runners on a public repo and consume free minutes.
- **Review surface:** reviewers can see every Enterprise component in the tree, exactly where it will plug in.

# Enterprise rollout

The operational procedure to plug the Enterprise components into the platform. The decision, the four guards and the per-component seams are in [ADR 0001](../adr/0001-enterprise-modules-in-repo.md); this file turns them into an ordered procedure.

**Status:** designed, not yet executed. The Demo is still in progress (see the status table in the repository README). The procedure is kept in Git so the plug-in step is visible on day one and reviewed as the Enterprise modules land; it will be exercised, and corrected, when the first real Enterprise rollout happens.

## Preconditions

- The Demo has been deployed end to end at least once, so every seam has been validated by a real apply.
- Every Enterprise module in the catalog of [`01-overview.md`](01-overview.md) has its module, stack folder and `enterprise.hcl` entry in the repository, with CI green (fmt, validate, tflint, checkov, `terraform test` with the mock provider, Conftest against the Enterprise policy rules).
- The Enterprise subscriptions exist under the management-group hierarchy in [`04-governance-enterprise-layer.md`](04-governance-enterprise-layer.md) (hub, dev, qa, prod, data), each with its own state storage account bootstrapped by `terraform/bootstrap/<env>/`.
- Entra ID P2 licences are permanent on the admin and approver accounts (the Demo's P2 trial, or the free-tier fallback from [L3-02](../review/architecture-review-2026-12.md), has already proven the identity model).

## Procedure

Run the steps in order. Each step is a separate pull request so the change is reviewable on its own; a single PR that flips everything at once is rejected by review.

1. **Unassign or rescope guard 4.** In `_global/governance`, remove the Azure Policy assignment that denies `tags.profile == "enterprise"` at the Demo subscription scope, *or* rescope it to non-prod subscriptions only in the Enterprise layout. The policy definition stays in the repository — only the assignment changes. Without this step, every Enterprise apply in step 5 fails at the Azure API.
2. **Add `enterprise.hcl`.** Copy `_profiles/demo.hcl` to `_profiles/enterprise.hcl`; add every Enterprise stack to the per-environment `units` lists; set the Enterprise sizing (`zones = [1,2,3]`, `redundancy = "ZRS"`, on-demand node pools, GP PostgreSQL SKU, Backup vault soft delete on, Key Vault purge protection on per [ADR 0003](../adr/0003-demo-key-vault-lifecycle.md)). Keep `demo.hcl` unchanged so a rollback is a single-line revert.
3. **Flip the profile selector.** In `terraform/live/root.hcl`, change `profile = "demo"` to `profile = "enterprise"`. This is the single switch that makes every stack read `enterprise.hcl` and tag every resource `profile = enterprise`. The PR runs CI against the Enterprise profile for the first time; expect to fix anything the `tests/` folder missed.
4. **Per-component plug-ins.** Apply the "Enterprise plug-in" column of the seams table in [ADR 0001](../adr/0001-enterprise-modules-in-repo.md): add the new hub stacks (`hub/firewall`, `hub/vpn`, `hub/dns-resolver`, `hub/ddos`), the prod stacks (`prod/frontdoor`, `prod/redis`), the DR folders (`hub-dr/`, `prod-dr/`) and the data folder (`data/`); flip the module inputs the Enterprise profile reads (`outbound_type`, `front_door_only`, `use_remote_gateways`, `ddos_protection_plan_id`). One PR per stack is recommended; each has its own plan review.
5. **Apply.** Run `terragrunt run --all apply` under the gated prod workflow (approval required; one stack per job for prod per [`06-deployment-control.md`](06-deployment-control.md)). The ordering is computed by Terragrunt from the dependency blocks; no manual order is needed.
6. **Rebuild creation-time-fixed resources.** AKS clusters with the new `outboundType` and `zones`, and PostgreSQL servers with zone-redundant HA, cannot be modified in place — they must be rebuilt from code. Destroy and re-apply each affected stack under the gated workflow. The platform is designed around rebuild-from-code (see [ADR 0001](../adr/0001-enterprise-modules-in-repo.md)), so no application state is in AKS or in a short-lived PostgreSQL server; restore PostgreSQL data from the geo-restore of the previous Enterprise backup.

## Rollback

A single PR revert of step 3 (`profile = "enterprise"` → `profile = "demo"`) switches every stack back to the Demo profile on the next apply. The Enterprise modules and stack folders stay in the repository; only their inclusion in the active profile changes. Guard 4 can be reassigned at the Demo subscription scope in the same PR.

Rollback does not undo the resource rebuild in step 6: an AKS cluster rebuilt with `outboundType = userDefinedRouting` stays that way until it is rebuilt again with `outboundType = userAssignedNATGateway`. Treat step 6 as the point of no easy return.

## Running cost

Zero until step 5 reaches Azure. The seams in the Demo are subnet reservations, route tables and null module inputs; none of them bills. From step 5 onwards the Enterprise cost column of [`14-cost-estimate.md`](14-cost-estimate.md) applies in full (Azure Firewall, Front Door Premium, zone-redundant everything, DR region).

## What this procedure does not cover

- Organisational decisions: who approves the prod environment for the real customer, who holds the break-glass accounts, where the hardware MFA tokens live, what the compliance-mapping evidence looks like. These are decided before the first plug-in PR, not here.
- Migration of workload data out of the Demo subscription (synthetic by design — see [`01-overview.md`](01-overview.md)). An Enterprise customer brings their own workload; the platform does not move Demo data across subscriptions.
- A single one-off validation deploy of the highest-risk Enterprise components in the Demo subscription — tracked separately as [L11-02](../review/architecture-review-2026-12.md).

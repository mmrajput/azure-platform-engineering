# ADR 0003 — Demo Key Vault lifecycle

- **Status:** Proposed
- **Drafted by:** Claude, 2026-12-03 (L4 review)
- **Decided by:** engineer, pending
- **Supersedes:** the "Names carry a per-build suffix" wording for Key Vault in [`06-deployment-control.md`](../architecture/06-deployment-control.md), [`13-storage-backup-dr.md`](../architecture/13-storage-backup-dr.md) and [`20-kickoff-prompt.md`](../architecture/20-kickoff-prompt.md), and the "Key Vault with purge protection" row of the threat table in [`11-security.md`](../architecture/11-security.md) *for Demo vaults only*
- **Applies to:** L4 (IaC naming), L6 (platform services), L10 (teardown)

## Context

Two design statements about Demo Key Vault contradict each other:

1. **Per-build suffix (docs 06, 13, 20).** The vault name carries a per-build suffix so a soft-deleted vault from the previous session never blocks the next apply. This was the original design to avoid the `VaultAlreadyExists` error on re-create.
2. **Stable `keyvault_name` annotation (doc 08, line 75).** The spoke's `argocd-registration` stack writes a stable `keyvault_name` annotation on the ArgoCD cluster secret. Every ApplicationSet reads that annotation into its Helm values. **If the vault name changes every session, every Application must re-sync to the new name on every session.** A session where ArgoCD syncs before the cluster-secret annotation updates (race) pulls secrets from the previous session's soft-deleted vault — which either fails or succeeds with stale values. Both outcomes are worse than the `VaultAlreadyExists` error the per-build suffix was meant to avoid.

Related: doc 11's threat table lists "Key Vault with purge protection" as a data-protection control. With purge protection **on**, a soft-deleted vault cannot be purged until its retention window elapses (minimum seven days, default 90). A platform that creates and destroys a vault every session accumulates soft-deleted vaults at the rate of one per session and hits the **250-vault-per-region soft limit** in month 8 at one session per day. The 90-day default guarantees the problem; even 7 days means every active vault counts twice (one live + one soft-deleted) against the limit.

Purge protection is a *Data* control in the threat table ([`11-security.md`](../architecture/11-security.md)). In the Demo, every secret is synthetic and regenerated each session, so the control protects nothing the Demo needs protected. In Enterprise, the same vaults hold real secrets and purge protection is a regulatory requirement.

## Decision

Treat Key Vault lifecycle as a `profile = demo` vs `profile = enterprise` difference, exactly like zone-redundant PostgreSQL and the other prod-grade rules in [`06-deployment-control.md`](../architecture/06-deployment-control.md). The `keyvault` module takes the lifecycle inputs; the profile sets them.

| Setting | Demo (`profile = demo`) | Enterprise (`profile = enterprise`) |
| --- | --- | --- |
| `name` | Stable per environment: `kv-hub-<env>-<region-short>`, `kv-dev-<region-short>`, `kv-prod-<region-short>`. The same name is re-created session over session. | Same shape, with the region-short covering DR regions too. |
| `purge_protection_enabled` | `false` | `true` (regulatory requirement) |
| `soft_delete_retention_days` | `7` (the Azure minimum) | `90` (the Azure default and typical regulated-customer requirement) |
| Teardown step | `down.sh` calls `az keyvault purge --name <name> --location <region>` after `terragrunt destroy` completes on the stack that owns the vault. The CI identity holds `Key Vault Contributor` scoped to the resource group only (needed for the purge call), nothing wider. | No purge step; the vault is a persistent production resource. Teardown is never run against Enterprise. |

Purge protection stays **on** for the Enterprise profile, so the `Key Vault with purge protection` line in [`11-security.md`](../architecture/11-security.md) is correct for Enterprise and wrong for Demo. The threat-table row is updated to say "Key Vault with purge protection (Enterprise); Demo vaults carry seven-day soft delete, purged at teardown — see [ADR 0003](../adr/0003-demo-key-vault-lifecycle.md)."

The Azure Policy rule that **requires** purge protection in [`04-governance-enterprise-layer.md`](../architecture/04-governance-enterprise-layer.md) targets `tags.profile == "enterprise"` and never matches a Demo vault. The matching Conftest rule in `policy/keyvault.rego` uses the same `profile` condition. Neither rule changes.

### What the stable name buys

- The `keyvault_name` annotation on the cluster secret is stable session over session, so ApplicationSets pulling it into Helm values never see a vault name change. No race between cluster-secret update and ApplicationSet sync.
- A soft-deleted vault from the previous session blocks `az keyvault create` with `VaultAlreadyExists`. Because teardown purges the vault, the next session finds no soft-deleted record and creates the vault cleanly. If a teardown is interrupted before the purge call (power loss, cancelled workflow), `up.sh` begins with a `az keyvault purge` for each expected Demo vault name (idempotent; succeeds or returns "not found") before `terragrunt apply` runs, so a cancelled destroy never blocks the next build.
- The `up` and `down` workflow durations are unchanged: `az keyvault purge` is a single API call that completes in seconds.

### What the stable name costs

- The CI identity for the environment needs `Key Vault Contributor` at the resource-group scope (not subscription). The existing identity already holds Contributor on its environment resource groups, so no new role assignment is needed; the existing permission is sufficient.
- If purge protection is ever *also* enforced by an Azure Policy applied to the Demo subscription, the purge call fails and the Demo vault accumulates in the soft-deleted state until manually purged. The policy in [`04-governance-enterprise-layer.md`](../architecture/04-governance-enterprise-layer.md) carries the `profile = enterprise` condition precisely so this cannot happen; the condition must stay. A CI check in `scripts/check-units.sh` fails if any policy named `require-kv-purge-protection` does not carry the `profile = enterprise` condition.

## Options considered

- **A. Per-build suffix (current design, docs 06 and 13).** Avoids `VaultAlreadyExists` with no teardown work. Breaks the stable `keyvault_name` cluster-secret annotation every session; needs an ApplicationSet re-sync per session with a race window where ArgoCD can read a stale annotation. Soft-deleted vaults accumulate until the 90-day (or 7-day) retention elapses, hitting the 250-vault-per-region soft limit on a fast cadence. **Rejected.**
- **B. Stable name, purge protection off, purge in teardown (chosen).** Cluster-secret annotation is stable. No vault accumulation. Purge protection is kept on for Enterprise through the profile, so the data-protection control is still in place where it protects real data. **Chosen.**
- **C. Stable name, purge protection on, accept soft-deleted accumulation.** Cluster-secret annotation is stable. Purge protection stays on everywhere. Soft-deleted vaults accumulate for seven days minimum and are never purged. One session per day × seven-day retention = seven live vaults per environment in the soft-delete buffer at steady state, times three environments = 21; well under the 250-per-region limit *for the Demo cadence* but inflates linearly if the cadence rises. The soft-deleted vault name reservation still blocks a session that falls inside its predecessor's retention window, which the Demo cadence does avoid at the 24-hour mark but not at a faster cadence. **Rejected:** the price of keeping the cadence-limited safety is worth less than keeping the Enterprise-grade purge protection in a Demo that holds only synthetic secrets.

## Consequences

- **Documentation:** doc 06's `Teardown must actually finish` bullet is rewritten to drop the per-build suffix for Key Vault (the Backup vault's per-build suffix is unaffected). Doc 13's `Key Vault` section is rewritten to describe the Demo vs Enterprise split. Doc 11's threat-table row is annotated with the Demo exception. Doc 14's teardown note names the `az keyvault purge` step. Doc 20's one-liner on Key Vault names is dropped.
- **Code impact (not in this session):** the `keyvault` module gains the `purge_protection_enabled` and `soft_delete_retention_days` inputs, defaulted from the profile. `down.sh` gains an `az keyvault purge` step after the stack that owns the vault is destroyed. `up.sh` gains a pre-apply purge-if-exists step for each expected Demo vault name. A Conftest rule in `policy/keyvault.rego` asserts `profile == "demo"` ⇒ purge protection off, and `profile == "enterprise"` ⇒ purge protection on; the rule has `conftest verify` tests for both profiles.
- **Budget:** €0. Key Vault pricing is per operation, not per vault; purge is a single call.
- **Backout:** revert to option A (per-build suffix) if the stable-name path ever proves unworkable — in practice only if Microsoft changes the `az keyvault purge` semantics. No data-loss risk on backout because Demo secrets are synthetic.

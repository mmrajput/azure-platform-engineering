# ADR 0003 — Key Vault in the persistent layer

- **Status:** Proposed
- **Decided by:** engineer, pending
- **Applies to:** L4 (persistent layer, teardown behaviour), L6 (platform services), L11 (threat table)

## Decision

Key Vault moves into `_global/foundation`, the persistent layer. One vault per environment (`kv-hub-<region-short>`, `kv-dev-<region-short>`, `kv-prod-<region-short>`), **never destroyed between sessions**, with 90-day soft delete and purge protection on in both Demo and Enterprise. The Demo gets the Enterprise lifecycle — the simplest honest way to keep the blueprint claim literally true and to preserve externally-provided secrets (Grafana OIDC client secret, Infracost API key, tier-1 upstream credentials) across teardown.

Cost is negligible: Key Vault bills per operation, not per hour. An idle vault between sessions carries no fixed charge.

## Secret handling: the vault is the source of truth; Terraform reads, never writes

Every secret in the vault lives there once, not per session. Two kinds:

- **Externally-provided secrets.** Written by the engineer with `az keyvault secret set`, listed per secret in a new "Secrets catalogue" subsection in [`11-security.md`](../architecture/11-security.md) with the owner, source and rotation procedure.
- **Platform-generated secrets** (currently the PostgreSQL password; others if a future workload needs one). Created once by `scripts/bootstrap/seed-vault.sh`, which checks `az keyvault secret show` first and only calls `az keyvault secret set` if the secret is absent — no-op on every session after the first. The generator is `openssl rand -base64 32`, run inside the script, so the random value never lands in Terraform state.

Terragrunt stacks never generate these secrets. The PostgreSQL stack reads the password with `data "azurerm_key_vault_secret"` and passes it to `azurerm_postgresql_flexible_server`. `random_password` is not in the Terraform graph for anything that must survive teardown. This removes the "state and vault disagree about lifecycle" problem the earlier session-scoped design had: the vault is authoritative, Terraform is read-only against it, and rotation is always an explicit operation that leaves an audit entry.

## Roles

- `_global/foundation` is applied by the engineer locally with their own rights — including Key Vault write on the new vaults.
- CI identities (`mi-ci-hub`, `mi-ci-dev`, `mi-ci-prod`) hold **Key Vault Secrets User** on their environment's vault — read-only data-plane. They can read secrets at apply time (the PostgreSQL password lookup) but cannot write. The management-plane role stays at **Reader** on the vault resource itself.
- The engineer and the two break-glass accounts hold **Key Vault Secrets Officer** on all vaults. This is the only identity path to `set` a secret; rotation is therefore always deliberate.
- Workloads use the Secrets Store CSI driver with Workload Identity, as in [`08-deployment-workflow.md`](../architecture/08-deployment-workflow.md); each workload identity gets Secrets User on the vault, scoped to the specific secrets it needs through access policies or per-secret role assignments at Enterprise scale.

## Backup vault is unaffected

Backup vault stays session-scoped with soft delete off and a per-build name suffix, because its own teardown problem (soft-deleted backup data cannot be purged before retention elapses, blocking `down.sh`) is unrelated to Key Vault. That decision in [`13-storage-backup-dr.md`](../architecture/13-storage-backup-dr.md) stands.

## Consequences

- [`05-iac-terragrunt.md`](../architecture/05-iac-terragrunt.md): the `_global/foundation` row in the persistent-layer table names Key Vaults alongside the resource groups, OIDC identities and budgets.
- [`06-deployment-control.md`](../architecture/06-deployment-control.md): the "Teardown must actually finish" bullet drops its Key Vault mention entirely — the vault is persistent and `terragrunt destroy` never reaches it.
- [`11-security.md`](../architecture/11-security.md): the *Data* threat-table row says purge protection is on everywhere; a new "Secrets catalogue" subsection lists each expected secret with owner, source and rotation.
- [`13-storage-backup-dr.md`](../architecture/13-storage-backup-dr.md): the Key Vault section is rewritten — persistent, purge-protected in both profiles, read-not-write pattern, `seed-vault.sh` named.
- [`14-cost-estimate.md`](../architecture/14-cost-estimate.md): the teardown note drops the `az keyvault purge` sentence; Key Vaults join the persistent-layer running-cost line (close to €0).
- [`20-kickoff-prompt.md`](../architecture/20-kickoff-prompt.md): the teardown one-liner drops the Key Vault purge reference.
- **Code impact (not in this session):** `_global/foundation` gains a `keyvault` module (one vault per environment, Secrets User for the matching CI identity); `scripts/bootstrap/seed-vault.sh` is written in phase 1b and seeds the PostgreSQL password on first run; the PostgreSQL stack switches to a `data "azurerm_key_vault_secret"` lookup in phase 4.


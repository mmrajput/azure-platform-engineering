# ADR 0003 — Key Vault in the persistent layer

- **Status:** Accepted
- **Decided by:** Mahmood Rajput, 2026-12-04
- **Applies to:** [`05-iac-terragrunt.md`](../architecture/05-iac-terragrunt.md) (persistent layer), [`11-security.md`](../architecture/11-security.md) (secrets catalog), [`13-storage-backup-dr.md`](../architecture/13-storage-backup-dr.md) (backup vault note)

Revised 2026-12-07.
Revised 2026-12-08: wording shortened; decision unchanged.
Revised 2026-12-22: shortened to Decision and Consequences. The secret inventory and rotation detail now live only in [`11-security.md`](../architecture/11-security.md); decision unchanged.
Revised 2026-12-31: hub unit `02-shared` renamed `shared-services`; wording only, decision unchanged.

## Decision

Key Vault moves into `_global/foundation`, the persistent layer. There is one vault per environment (`kv-hub-<region-short>`, `kv-dev-<region-short>`, `kv-prod-<region-short>`), **never destroyed between sessions**, with 90-day soft delete and purge protection in both Base Edition and Enterprise Edition. Base Edition gets the Enterprise Edition lifecycle, which keeps the blueprint claim literally true and preserves externally issued secrets across teardown. Cost is negligible: Key Vault bills per operation, not per hour.

**Network:** Key Vault is a regional PaaS service, so only its private endpoint (PE) is VNet-attached. The persistent layer holds the three vaults (public network access disabled) and the `privatelink.vaultcore.azure.net` private DNS zone. Each vault's PE and the DNS zone link to the session VNet are session-scoped, created in `hub/shared-services`, `dev/network` and `prod/network` and destroyed on teardown. PEs and zone links cost €0 per hour, so rebuilding them is free.

**Secrets:** every secret is listed in `scripts/bootstrap/secrets.yaml`, and `scripts/bootstrap/seed-vault.sh` is idempotent: it generates platform secrets that are absent and never touches `external: true` ones, which the engineer sets by hand. Terraform only reads secrets (`data "azurerm_key_vault_secret"`), so no random value that must survive teardown enters the Terraform graph. Rotation always writes a new version. The script runs from the hub runner in phase 3, because in phase 1b the engineer's laptop has no path to a vault whose public access is disabled. Details: [`11-security.md`](../architecture/11-security.md).

**Roles:**

- `_global/foundation` is applied by the engineer locally, with Key Vault write on the new vaults.
- CI identities (`mi-ci-hub`, `mi-ci-dev`, `mi-ci-prod`) hold **Key Vault Secrets User** on their environment's vault: read-only data plane, plus Reader on the vault resource.
- The engineer and the two break-glass accounts hold **Key Vault Secrets Officer** on all vaults. This is the only path to set a secret, so rotation is always deliberate.
- Workloads use the Secrets Store CSI driver with Workload Identity ([`08-deployment-workflow.md`](../architecture/08-deployment-workflow.md)), each scoped to the secrets it needs.

The Backup vault is unaffected. It stays session-scoped with soft delete off and a per-build name suffix, as set in [`13-storage-backup-dr.md`](../architecture/13-storage-backup-dr.md).

## Consequences

- `_global/foundation` gains a `keyvault` module (one vault per environment, Secrets User for the matching CI identity) and the private DNS zone. `hub/shared-services`, `dev/network` and `prod/network` each create a PE and the zone link.
- `scripts/bootstrap/secrets.yaml` is written in phase 1b (inventory only; the vaults stay empty until phase 3). `seed-vault.sh` is written in phase 3. The PostgreSQL stack switches to a Key Vault lookup in phase 4. The Grafana OIDC and ArgoCD GitHub auth secrets are set by hand in their phases.
- Budget: €0. Idle vaults add close to nothing to the persistent-layer running cost.

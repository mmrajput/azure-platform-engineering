# ADR 0003 — Key Vault in the persistent layer

- **Status:** Proposed
- **Decided by:** engineer, pending
- **Applies to:** L4 (persistent layer, teardown behaviour), L6 (platform services), L11 (threat table)

## Decision

Key Vault moves into `_global/foundation`, the persistent layer. One vault per environment (`kv-hub-<region-short>`, `kv-dev-<region-short>`, `kv-prod-<region-short>`), **never destroyed between sessions**, with 90-day soft delete and purge protection on in both Demo and Enterprise. The Demo gets the Enterprise lifecycle — the simplest honest way to keep the blueprint claim literally true and to preserve externally-provided secrets (Grafana OIDC client secret, Infracost API key, tier-1 upstream credentials) across teardown.

Cost is negligible: Key Vault bills per operation, not per hour. An idle vault between sessions carries no fixed charge.

## Secret inventory: one YAML, one script

Every secret the platform depends on is listed in `scripts/bootstrap/secrets.yaml` — one source of truth, reviewable in PRs, greppable:

```yaml
# scripts/bootstrap/secrets.yaml
secrets:
  - { name: pg-admin-password,          vault: dev }
  - { name: pg-admin-password,          vault: prod }
  - { name: grafana-oidc-client-secret, vault: hub, external: true }  # issued by Entra when the Grafana app is registered
  - { name: argocd-github-app-key,      vault: hub, external: true }  # issued by GitHub when the App or deploy key is created
```

`scripts/bootstrap/seed-vault.sh` iterates the file and, for each entry, checks whether the secret exists in the named vault:

- **Platform-generated** (no `external` field): if absent, generate a random value (`openssl rand -base64 32`) and set the secret. If present, leave it alone. Rotation is "delete the secret with `Secrets Officer` rights, re-run the script." The random value never lands in Terraform state — the script writes it straight to the vault.
- **External** (`external: true`): if absent, do nothing. The dependent pod then fails loudly at startup (Secrets Store CSI returns "secret not found") so the missing value is impossible to miss. The engineer sets the real value once per vault lifetime with `az keyvault secret set`, using the source noted in the YAML comment; rotation is a repeat of the same command. No silent failure mode: the secret is either absent (pod fails to start) or correct (pod runs).

The script is idempotent and runs in phase 1b (after `_global/foundation` creates the vaults). Every later session re-runs it as a no-op. Terragrunt stacks read secrets with `data "azurerm_key_vault_secret"` and pass values into resources — `random_password` is not in the Terraform graph for anything that must survive teardown. The vault is authoritative; Terraform is read-only against it; rotation is always an explicit operation that leaves an audit entry in the Entra sign-in log.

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
- [`11-security.md`](../architecture/11-security.md): the *Data* threat-table row says purge protection is on everywhere; a new "Secrets catalogue" subsection points at `scripts/bootstrap/secrets.yaml` as the source of truth and describes the two rotation procedures (delete-and-reseed for platform-generated, re-run `az keyvault secret set` for external).
- [`13-storage-backup-dr.md`](../architecture/13-storage-backup-dr.md): the Key Vault section is rewritten — persistent, purge-protected in both profiles, read-not-write pattern, `secrets.yaml` + `seed-vault.sh` named.
- [`14-cost-estimate.md`](../architecture/14-cost-estimate.md): the teardown note drops the `az keyvault purge` sentence; Key Vaults join the persistent-layer running-cost line (close to €0).
- [`20-kickoff-prompt.md`](../architecture/20-kickoff-prompt.md): the teardown one-liner drops the Key Vault purge reference.
- **Code impact (not in this session):** `_global/foundation` gains a `keyvault` module (one vault per environment, Secrets User for the matching CI identity); `scripts/bootstrap/secrets.yaml` and `seed-vault.sh` are written in phase 1b (the script iterates the YAML, generates random values for platform-generated entries, skips `external: true` entries); the PostgreSQL stack switches to a `data "azurerm_key_vault_secret"` lookup in phase 4; the Grafana OIDC and ArgoCD-GitHub-auth secrets are set by hand in their respective phases (9 and 3).


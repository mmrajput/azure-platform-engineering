# ADR 0005 — Secrets delivery: Secrets Store CSI driver, not External Secrets Operator

- **Status:** Accepted
- **Decided by:** Mahmood Rajput, 2026-12-04
- **Applies to:** [`11-security.md`](../architecture/11-security.md) (identity and secrets row), [`08-deployment-workflow.md`](../architecture/08-deployment-workflow.md) (what pods read)

Revised 2026-12-07.
Revised 2026-12-08: wording shortened; decision unchanged.

## Decision

Workloads read Azure Key Vault secrets through the **Azure Key Vault Provider for the Secrets Store CSI driver**, enabled as an AKS add-on (`key_vault_secrets_provider` on the `aks` module). Each pod declares a `SecretProviderClass`, mounts a CSI volume, and the driver fetches the secrets with the pod's Workload Identity at start. `secretObjects` materializes a Kubernetes `Secret` only where a chart requires one (PostgreSQL password); otherwise the secret lives on the tmpfs mount for the pod's lifetime only.

Four reasons CSI wins for this platform:

1. **First-party AKS add-on.** Microsoft upgrades it alongside the cluster; ESO is a community Helm chart the engineer would own.
2. **No long-lived Kubernetes `Secret` by default.** CSI writes to tmpfs, scoped to the pod. ESO materializes a `Secret` object visible to anything with `get secrets`.
3. **Fail-loud on a missing secret.** CSI blocks pod start if the mount fails; a missing value is a visible startup error, matching the rotation design in [ADR 0003](0003-persistent-key-vault.md). ESO materializes an empty `Secret` and the pod runs with stale or empty data.
4. **Per-workload scope.** `SecretProviderClass` names the workload identity and the specific secrets; ESO's `ClusterSecretStore` is cluster-wide by default.

Short summary: *"Pods read Key Vault through the AKS Secrets Store CSI driver with Workload Identity. No long-lived `Secret` object, no cluster-wide reconciler, and a missing secret fails the pod loudly."*

ESO would win only for workloads that need a cluster-wide reconciler view across many clusters, or non-Azure secret backends. Neither applies here.

## Consequences

- **Code impact (phase 3+):** `aks` module enables the `key_vault_secrets_provider` add-on; each workload chart in `gitops/workloads/` ships a `SecretProviderClass`. No ESO install, no ESO CRs.
- **Budget:** €0. The add-on is free.
- **Reversible:** switching to ESO later is a Helm install plus a per-workload CR rewrite; no Terraform or Azure change.

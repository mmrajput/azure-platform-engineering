# ADR 0005 — Secrets delivery: Secrets Store CSI driver, not External Secrets Operator

- **Status:** Accepted
- **Decided by:** engineer, 2026-12-04
- **Applies to:** L6 (platform services), [`11-security.md`](../architecture/11-security.md) (Identity and secrets row), [`08-deployment-workflow.md`](../architecture/08-deployment-workflow.md) (what pods read)

## Background

The 2026-11 critical review flagged a contradiction: an older draft of doc 01 listed "Key Vault + ESO" (External Secrets Operator) as the secrets layer, while docs 08 and 11 named "Secrets Store CSI driver with the Azure Key Vault provider". The architecture docs have since converged on the CSI driver; this ADR records *why*, so the question does not re-open in the next review.

Both tools solve the same problem: get a secret out of Azure Key Vault and into a pod. They differ in **how** and in **what the pod sees**.

## The two options

### Option A — Azure Key Vault Provider for Secrets Store CSI Driver (**chosen**)

The AKS-managed add-on installs two components: the CSI driver runtime, and the Azure Key Vault provider. Each pod that wants a secret declares a `SecretProviderClass` and mounts a CSI volume; the driver calls Key Vault with the pod's Workload Identity and writes the secret file into the mount at pod start. Optional `secretObjects` sync a Kubernetes `Secret` for consumers that cannot read files (PostgreSQL password via the `postgresql` Helm chart, for example).

- **Delivery model:** pull at pod start, poll every 2 minutes (configurable) for rotation.
- **Auth:** Workload Identity federation on the pod's ServiceAccount, scoped per workload.
- **Install:** AKS add-on enabled via the `aks` module's `key_vault_secrets_provider` block — Microsoft owns upgrades alongside the cluster.
- **Surface:** one `SecretProviderClass` per workload in `gitops/workloads/<app>/`.

### Option B — External Secrets Operator (ESO) with the `azurekv` provider

A cluster-wide reconciler watches `ExternalSecret` CRs and materialises each as a Kubernetes `Secret` by calling Key Vault with a `SecretStore` (per namespace) or `ClusterSecretStore` (per cluster) bound to a workload identity or service principal.

- **Delivery model:** reconciliation loop, always-on, every 1 hour by default.
- **Auth:** Workload Identity or a stored client secret; one identity per `SecretStore`.
- **Install:** Helm chart via ArgoCD; the project owns upgrades.
- **Surface:** one `ExternalSecret` per secret in `gitops/workloads/<app>/`.

## Why the CSI driver wins for this platform

1. **It's a first-party Microsoft add-on.** Secrets Store CSI driver on AKS is a Microsoft-supported add-on; upgrades land with AKS patch releases. ESO is community-maintained (Apache 2.0, well-run, but not an AKS add-on). On a one-engineer platform, "Microsoft patches it when they patch the cluster" is a real operational saving.
2. **No long-lived Kubernetes `Secret` by default.** CSI writes the secret into a tmpfs mount; it exists only while the pod exists. ESO materialises a `Secret` object that lives until the `ExternalSecret` is deleted — a reconciliation target that an attacker with `get secrets` can read. `secretObjects` on CSI can also materialise a `Secret`, but only for workloads that need one (the PostgreSQL password) and only as an opt-in per `SecretProviderClass`.
3. **The pod cannot start without the secret.** CSI blocks pod start until the mount succeeds; a missing secret is a noisy startup failure. This is exactly the "fail loudly" property ADR 0003 relies on for external-secrets rotation. ESO materialises an empty `Secret` and the pod starts reading stale or empty data — a silent failure mode.
4. **Scope is per-workload, not per-cluster.** A `SecretProviderClass` names the specific secrets and the specific workload identity. ESO's `ClusterSecretStore` is cluster-wide by default (`SecretStore` per namespace is better, one more object per app to maintain). On a small platform the extra object count isn't free.
5. **Rotation path is already written.** ADR 0003 names "Secrets Store CSI driver poll plus a pod restart" as the propagation for workload-read secrets. Switching to ESO would re-open that design.

## Where ESO would win (none of these apply)

- Workloads that only accept a Kubernetes `Secret` (Sealed-secrets style apps). Not the case here — the Secrets Store CSI driver's `secretObjects` already covers that.
- Teams that share one reconciler across many clusters and want a cluster-wide operator view. The Demo has one management cluster and two spokes; the view is already small.
- Non-Azure secret backends. Out of scope.

## Consequences

- **Code impact (phase 3+):** `aks` module enables the AKS add-on (`key_vault_secrets_provider`); each workload chart in `gitops/workloads/` ships a `SecretProviderClass`. No ESO install, no ESO CRs.
- **Budget:** €0. The add-on is free.
- **Reversible:** switching to ESO later is a Helm install + a per-workload CR rewrite. No Terraform or Azure change needed.

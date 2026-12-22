# ADR 0015 — Enable encryption at host on AKS node pools from day one

- **Status:** Accepted
- **Decided by:** Mahmood Rajput, 2026-12-09
- **Applies to:** `terraform/modules/aks`, `terraform/bootstrap/` (feature registration), [`11-security.md`](../architecture/11-security.md) (accepted-risk update), [`enterprise-components.md`](../architecture/enterprise-components.md) (creation-time register)
- **Requirements:** CR-02 (ISO 27001 A.8.24), CR-03 (DORA Art. 9 ICT risk)

Revised 2026-12-22: shortened to Decision and Consequences; decision unchanged.

## Decision

Every AKS node pool sets encryption at host (`enable_host_encryption = true`) from the first cluster. It encrypts the OS disk, temp disk and disk caches at the Azure host, which storage-level encryption alone does not cover. Regulated German customers under DORA and BaFin expect encryption at every storage layer.

The setting is fixed at node pool creation: enabling it later means recreating the pool. Because Base Edition must extend to Enterprise Edition without a cluster rebuild, it is set before the phase 3 cluster exists. The alternative, leaving it off as an accepted risk in `11-security.md`, was rejected because Base Edition could then not serve as a regulated-customer blueprint on this axis.

The subscription feature `Microsoft.Compute/EncryptionAtHost` must be registered first (one time, 15–30 minutes).

## Consequences

- `terraform/modules/aks` sets `enable_host_encryption = true` on each node pool.
- `terraform/bootstrap/` registers the `EncryptionAtHost` feature; `bootstrap.md` documents the step and the wait.
- The "Encryption at host for AKS nodes" row in `11-security.md` changes from accepted risk to mitigated, referencing this ADR. The creation-time register row in `enterprise-components.md` gets ✅ once the module change is applied.
- Budget: no extra charge with platform-managed keys (source: a Microsoft Q&A answer, not the pricing page). v5 VMs already encrypt temp and ephemeral OS disks; encryption at host adds disk caches and the host-to-storage flow.
- Before the phase 3 apply, verify that `Standard_D2as_v5` and `Standard_D4as_v5` are on the supported VM size list.

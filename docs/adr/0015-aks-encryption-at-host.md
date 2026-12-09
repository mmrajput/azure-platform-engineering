# ADR 0015 — Enable encryption at host on AKS node pools from day one

- **Status:** Accepted
- **Decided by:** Mahmood Rajput, 2026-12-09
- **Applies to:** `terraform/modules/aks`, `terraform/bootstrap/` (feature registration), [`11-security.md`](../architecture/11-security.md) (accepted-risk update), [`enterprise-components.md`](../architecture/enterprise-components.md) (creation-time register)
- **Requirements:** CR-02 (ISO 27001 A.8.24), CR-03 (DORA Art. 9 ICT risk)

## Context

Encryption at host on AKS node pools encrypts the OS disk and temporary disk at the Azure host level using platform-managed keys (or customer-managed keys if `disk_encryption_set_id` is set). Unlike Azure Storage Service Encryption alone, encryption at host covers data written to the node's temp disk and cached data before it leaves the host. For regulated German customers under DORA/BaFin, encryption of data at rest at every storage layer is a standard supervisory expectation.

This setting is **creation-time-fixed per node pool**: once a node pool is created without encryption at host, enabling it requires recreating the node pool. This is distinct from `disk_encryption_set_id` (which addresses CMK on the OS disk) and from Azure Storage Service Encryption (which applies at storage, not at host). Both can be enabled independently.

The threat model ([22-threat-model.md](../architecture/22-threat-model.md)) identifies this as a creation-time gap: Base Edition currently does not set `enableEncryptionAtHost = true`, leaving it as an accepted risk in `11-security.md`. Because Base Edition is a blueprint that must extend to Enterprise Edition without redesign, the fix must be in place before the first cluster is built in phase 3.

**Prerequisite:** the `EncryptionAtHost` subscription feature must be registered before `az aks nodepool create` is called with `--enable-encryption-at-host`. Feature registration is a one-time operation per subscription and may take 15–30 minutes. It must be added to `terraform/bootstrap/` and documented in `bootstrap.md`.

## Options

### Option 1 — Enable from day one (recommended)

Set `enableEncryptionAtHost = true` on every node pool in the `aks` module. Add `EncryptionAtHost` feature registration to `terraform/bootstrap/`.

**Advantages:**
- Satisfies regulated customer requirements without a cluster rebuild.
- Keeps the blueprint claim literal: Base Edition builds into an Enterprise Edition deployment for a regulated customer without cluster recreation.
- No additional cost with platform-managed keys (Microsoft Q&A answer, not the pricing page). Note: v5 VMs already encrypt temp and ephemeral OS disks; encryption at host additionally covers disk caches and the encrypted flow from host to storage. VM size support: verify that `Standard_D2as_v5` and `Standard_D4as_v5` are on the supported list before the phase 3 apply.

**Disadvantages:**
- Subscription feature registration must be added to `terraform/bootstrap/` and `bootstrap.md`.
- Not all VM sizes support encryption at host. Verify that `Standard_D2as_v5` and `Standard_D4as_v5` (Base Edition node sizes) are on the supported list before accepting this option; check [Azure docs](https://learn.microsoft.com/en-us/azure/virtual-machines/disks-enable-host-based-encryption-portal) for the current size list.
- Applying to a running node pool requires a node pool recreate; applies cleanly to new sessions.

### Option 2 — Accept current state

Leave `enableEncryptionAtHost = false` and continue noting it as an accepted risk in `11-security.md`.

**Disadvantage:** temp disk data and host cache are not covered. Regulated customers under BaFin or DORA Art. 9 may require justification. Base Edition cannot serve as a regulated-customer blueprint without a cluster rebuild on the encryption axis.

## Recommendation

Option 1 — enable from day one, before the phase 3 cluster creation. The bootstrap step is a one-time Terraform or CLI block; the module change is small. Verify VM size support and cost before the phase 3 apply.

## Consequences (if accepted)

- `terraform/modules/aks` adds `enable_host_encryption = true` on each node pool resource.
- `terraform/bootstrap/` adds subscription feature registration for `Microsoft.Compute/EncryptionAtHost`; `bootstrap.md` documents the step and its 15–30 minute wait.
- The accepted-risk row for "Encryption at host for AKS nodes" in `11-security.md` is updated: status changes from accepted risk to mitigated, referencing this ADR.
- The creation-time register row in `enterprise-components.md` is updated with ✅ once the module change is applied.
- **Budget:** no additional cost with platform-managed keys (Microsoft Q&A answer, not the pricing page); encryption at host adds no extra charge in this configuration. Note: v5 VMs already encrypt temp and ephemeral OS disks; encryption at host extends coverage to disk caches and the encrypted host-to-storage flow. VM size support: verify that `Standard_D2as_v5` and `Standard_D4as_v5` are on the supported list before the phase 3 apply.

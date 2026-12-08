# Storage, Backup and Disaster Recovery

How data is stored, protected, restored, and recovered after the loss of a zone or a region. The strategy rests on one principle: **rebuild what is code, back up only what is data.** Clusters, add-ons, workloads, dashboards and policies are defined in Git and recreated by Terragrunt and ArgoCD, so they need no backup. What cannot be recreated from Git (the database, uploaded media, the Terraform state, secrets that were not generated) gets layered protection with stated recovery targets.

## Scope in this project

| Part | Edition | Upgrade setting | Status |
| --- | --- | --- | --- |
| Storage design and data protection inside a region: point-in-time restore, versioning, soft delete, immutability, Azure Backup for AKS, an RA-GZRS state account | `base` | | Planned in phases 1–6 |
| Restore tests inside a region (state version, PostgreSQL point-in-time restore, blob recovery, namespace restore) | `base` | | Planned (timed when run) |
| Zone redundancy: zone-redundant PostgreSQL HA, three-zone AKS, `Premium_ZRS` disks | `base` (settings) | `aks.zones`, `postgres.ha_mode` | Available via `env.hcl.settings` |
| Regional protection: geo-redundant PostgreSQL backup, RA-GZRS prod media, vaulted long-term backups | `base` (settings) | `postgres.geo_backup`, `blob.prod_media_redundancy` | Available via `env.hcl.settings` |
| Regional disaster recovery: second hub, second prod, ACR geo-replication, the second Front Door origin, the region failover runbook and drill | `enterprise` | | Enterprise Edition component; see [Enterprise Components](enterprise-components.md). No `hub-dr/` or `prod-dr/` folders in this project. |
| On-premises copy: pull-based backup to a customer datacenter over the VPN | `enterprise` | | Enterprise Edition component; requires VPN Gateway + DNS Private Resolver |

Enterprise Edition components are design targets documented in [Enterprise Components](enterprise-components.md). Their recovery targets are design targets, not measured figures, and the results file says so.

Related files: [Infrastructure as Code](05-iac-terragrunt.md) and [Deployment Control](06-deployment-control.md) for how environments are rebuilt; [Deployment Workflow](08-deployment-workflow.md) for the GitOps side; [Security](11-security.md) for deletion and ransomware protection; [Cost Estimate](14-cost-estimate.md).

## Facts the design rests on

- Germany West Central is paired with Germany North, a restricted region without availability zones, available only on request. Every feature that replicates to the paired region would land where this subscription cannot go without an access request.
- PostgreSQL Flexible Server provisioning in Germany West Central has been limited to Enterprise Agreement customers because of capacity, and similar restrictions have been reported for other regions, West Europe included. The region must be checked for this subscription, not assumed.
- Geo-redundant backup for PostgreSQL can be chosen only when the server is created.
- Key Vault replicates to the paired region by itself, but failover is Microsoft-initiated, best effort, and read-only afterwards. That is not a DR plan.
- The clusters hold almost no state of their own: Prometheus, Loki and Tempo keep long-term data in Blob; ArgoCD, Grafana and policy live in Git. A cluster's recovery time is the time `up.sh` takes.
- Backups that live with a resource are deleted with it. Base Edition data is synthetic, so that is fine, but a locked, immutable Backup vault would survive and block `down.sh`.

## Region decision (ADR in phase 1)

| Option | For | Against |
| --- | --- | --- |
| **West Europe primary, North Europe DR** | Both regions with availability zones, a standard pair, so every paired-region feature works and DR drills need no access request; matches the West Europe prices the cost estimate assumes | Data stays in the EU but not in Germany; capacity restrictions are possible here too |
| Germany West Central primary, Germany North DR | Data stays in Germany, which some German customers ask for | Germany North needs an access request and has no zones; PostgreSQL capacity in Germany West Central is restricted for non-EA subscriptions |
| A primary plus a non-paired DR region (for example Sweden Central) | An open DR region | Paired-region features do not apply: no geo-restore, no cross-region restore of the Backup vault; DR relies on cross-region read replicas and customer-managed copies, which costs more and is harder to drill |

**Recommendation for this project:** West Europe with North Europe. DSGVO requires data protection, not data in Germany; EU regions satisfy it. Record Germany West Central with Germany North as the variant for customers who require in-country data, including the access request. In phase 1, before deciding, check with `az postgres flexible-server list-skus`, `az aks get-versions` and the Azure Managed Redis SKU list that this subscription can create each service in the chosen regions, and name a fallback region (North Europe or Sweden Central) in the ADR. Request quota or region access early if a check fails.

The region is set once per environment in `env.hcl`, so this decision is a value, not a design change.

## Data inventory and tiers

| Data | Where | Can it be recreated from Git? | Tier |
| --- | --- | --- | --- |
| Terraform state | Storage account in `terraform/bootstrap/` | No, and every rebuild needs it | 0 |
| Git repository | GitHub | It is the source; a mirror would protect against losing access (documented, not built) | 0 |
| Persistent layer: identities, role assignments, policy, Entra configuration | Entra ID and the `_global` stacks | Yes: all in Terraform except Conditional Access, which is exported as code during the trial | 0 |
| Shop database | PostgreSQL Flexible Server | No | 1 |
| Uploaded media | Blob Storage | No | 1 |
| Secrets not generated by Terraform (API keys) | Key Vault | No | 1 |
| Container images | ACR | Yes: third-party images are re-imported from `images.lock` and the workload is re-released by `release-images` every session | 2 |
| Audit logs (Key Vault, AKS audit, Activity Log archive) | Storage, the persistent Log Analytics workspace | No; needed for compliance and investigations | 1 |
| Clusters, add-ons, workloads, ArgoCD, Grafana dashboards, policies | AKS, Git | Yes | 2 |
| Generated secrets (database admin passwords, identities) | Key Vault | Yes, Terraform recreates them | 2 |
| Data platform (Fabric OneLake), Enterprise Edition component | Fabric capacity in the data subscription | Yes: bronze re-mirrored from PostgreSQL, silver and gold rebuilt from transformation code in Git | 2 |
| Metrics, logs, traces | Blob behind Prometheus, Loki, Tempo; Log Analytics | No, but losing them is acceptable | 3 |
| Cache and Celery queue | Redis | No; a cache refills, queued tasks are retried by the application | 3 |

## Recovery targets

RPO is how much data may be lost, RTO is how long recovery may take. The full table is the target for a production shop. Base Edition proves the rows for bad deployments, bad migrations and accidental deletion with timed restores; zone and region rows depend on `env.hcl.settings` upgrades or Enterprise Edition components and stay design targets until they are adopted.

| Scenario | Tier 0 | Tier 1: database | Tier 1: media | Tier 2: platform | Tier 3 |
| --- | --- | --- | --- | --- | --- |
| Pod or node failure | — | Automatic, no loss | Automatic, no loss | Automatic (Kubernetes reschedules) | Automatic |
| Availability zone failure | No loss, automatic | RPO 0, RTO about 2 minutes (zone-redundant HA failover) | RPO 0, automatic (zone-redundant storage) | RTO minutes; nodes in the remaining zones | Partial loss acceptable |
| Bad deployment or bad migration | Restore an earlier state version | RPO under 5 minutes, RTO under 1 hour (point-in-time restore to a new server) | Restore earlier blob versions | `git revert`, ArgoCD rolls back | — |
| Accidental deletion of a resource | Versioning and soft delete | Restore from backup; delete lock prevents it in prod | Soft delete, versioning | Recreate from Git | — |
| Malicious deletion or ransomware | Versions protected by a separate identity | Immutable vaulted backups | Immutable versions and soft delete | Recreate from Git | — |
| Region outage | RPO about 15 minutes, RTO 1 hour (state readable in the secondary region, writable after account failover) | RPO under 1 hour (geo-restore), RTO 4 hours | RPO about 15 minutes, RTO 4 hours | RTO 4 hours (hub-dr and prod-dr built from code) | Not recovered |

The 4-hour regional RTO is a design target, not measured in this project, because regional DR is documented but not drilled. It comes from the rebuild: the hub stacks and the prod spoke each stay under the 30-minute apply limit, the firewall and management clusters are the slowest, and geo-restore runs in parallel. Every session measures the real rebuild time of the platform (see Proving recovery).

## Protection per data store

### PostgreSQL Flexible Server

| Setting | Base Edition dev | Base Edition prod | Enterprise Edition prod |
| --- | --- | --- | --- |
| Availability | Single zone, Burstable | GP + zone-redundant HA when `postgres.ha_mode = "ZoneRedundant"` | Zone-redundant HA (required from day one) |
| `postgres.sku` setting | `B_Standard_B1ms` | `GP_Standard_D2ds_v5` | `GP_Standard_D2ds_v5` or higher |
| `postgres.ha_mode` setting | `null` | `"ZoneRedundant"` | `"ZoneRedundant"` |
| Backup retention (point-in-time restore) | 7 days (`postgres.retention_days = 7`) | 35 days when `postgres.retention_days = 35` | 35 days (the maximum) |
| Geo-redundant backup | Off (`postgres.geo_backup = false`) | On when `postgres.geo_backup = true` (**set at creation**) | On (**set at creation**) |
| Long-term retention | — | — | Vaulted backups in a Backup vault (immutable, monthly for 12 months) |
| Delete lock | No | Yes | Yes |
| Logical export | — | Weekly `pg_dump` of prod to Blob, from phase 6 | Same |

A point-in-time restore always creates a new server. The runbook restores to a new server, verifies it, then switches the workload's connection secret in Key Vault; the old server is kept until the restore is accepted.

### Blob Storage

Every storage account comes from one module with secure defaults (see [Security](11-security.md)): shared key access disabled, public network access disabled, minimum TLS 1.2. Protection depends on what the account holds:

| Account | Redundancy | Protection | Lifecycle |
| --- | --- | --- | --- |
| Terraform state | RA-GZRS | Versioning, blob soft delete 30 days, container soft delete, delete lock | Keep old versions 90 days |
| Prod media | `blob.prod_media_redundancy` setting: `LRS` (Base Edition default) or `RA-GZRS` (Base Edition upgraded) | Versioning, blob soft delete 14 days, change feed, point-in-time restore for block blobs (14 days) | Old versions to Cool after 30 days |
| Dev media | LRS | Soft delete 7 days | — |
| Monitoring data (Loki, Tempo, Prometheus long-term) | ZRS | None beyond redundancy; tier 3 | Delete after the retention period, 30 days in Base Edition, 13 months when the retention requirement is adopted |
| Audit logs | ZRS | Time-based immutability policy (write once, read many) for the retention period, not locked in Base Edition | Cool after 30 days, Archive after 180 days |
| `pg_dump` exports | LRS (Base Edition); RA-GZRS when `blob.prod_media_redundancy = "RA-GZRS"` | Versioning, soft delete | Delete after 90 days |

The data platform has no storage account of its own: its tables live in Fabric's OneLake and are recovered by re-initialising the mirror from PostgreSQL and re-running the transformations from Git (see [Data Platform](15-data-platform.md)).

### Key Vault

- **Persistent, same posture in Base Edition and Enterprise Edition** (see [ADR 0003](../adr/0003-persistent-key-vault.md)). Every vault lives in `_global/foundation`, runs with 90-day soft delete and purge protection on, and is never destroyed between sessions — Base Edition gets the same vault lifecycle as Enterprise Edition, so the posture is one and the same. The `privatelink.vaultcore.azure.net` DNS zone is also persistent; each environment's private endpoint and VNet link are session-scoped (created in `hub/02-shared`, `dev/network`, `prod/network`; destroyed on teardown; PEs cost nothing per hour so the rebuild-per-session is free).
- **Secrets inventory and seeding.** Every secret the platform depends on is listed in `scripts/bootstrap/secrets.yaml`. `scripts/bootstrap/seed-vault.sh` runs from the hub runner in phase 3 (the first phase where the vault's private endpoint exists) and creates platform-generated secrets with a random value if absent; `external: true` entries (Grafana OIDC client secret, ArgoCD GitHub auth) are set by hand once per vault lifetime. Terragrunt stacks read secrets with `data "azurerm_key_vault_secret"` and never write — the vault is authoritative.
- One vault per region and environment, never shared across regions. The DR region gets its own vault, seeded by the same `seed-vault.sh` path and by the same documented procedure for the few external secrets.
- External secrets (tier 1) are also kept, encrypted, in a second location outside the platform (for example a password manager), because Key Vault backups can only be restored within the same geography and subscription.

### Container Registry

- Premium, rebuilt every session: third-party images from `images.lock`, the workload from `release-images`. Zone redundancy and geo-replication to the DR region are Enterprise Edition components.
- Images are referenced by digest; promotion copies the same digest. Keyless signatures are re-created with each release, so no signing key needs protecting.

### Kubernetes workloads

- **One backup tool: Azure Backup for AKS.** It is the Azure-native choice, supports vaulted backups with immutability and cross-region restore to the paired region, and is managed like every other Azure backup. Velero is not used.
- **Scope: stateful namespaces only.** Clusters are rebuilt from Git; the backup covers persistent volumes and the Kubernetes resources of namespaces that hold state the platform cannot recreate. In this design that is close to nothing, which is the point; the backup exists for workloads added later.
- The Backup vault and the cluster must be in the same region and subscription. The Base Edition vault uses locally redundant storage; an Enterprise Edition prod vault uses geo-redundant storage with cross-region restore. Backups run once a day, the frequency the service supports.
- **Zone-redundant disks** (`Premium_ZRS`, Enterprise Edition component) for any persistent volume in prod, so a pod can move to another zone with its data; locally redundant disks bind a pod to one zone.

### Terraform state and Git

- The state account is RA-GZRS: readable in the secondary region at once, writable there after a customer-initiated account failover. The DR runbook includes that failover as its first step when the primary region is down.
- A Git mirror outside GitHub is part of the documented design for customers; in this project GitHub and the engineer's clones are accepted as enough.

### Redis

Tier 3. Base Edition Redis runs in-cluster without persistence. The Azure Managed Redis Enterprise Edition component runs without persistence or geo-replication by default; after a failure the cache refills and queued tasks are retried. A workload that uses Redis as a primary store must state that in its onboarding, and gets persistence then.

## Disaster recovery

**Regional DR is an Enterprise Edition component.** No `hub-dr/` or `prod-dr/` folders exist in this repository. The module interface spec, plug-in effects, `env.hcl` lines, policies, cost and test plan are in [Enterprise Components](enterprise-components.md) under the "Regional DR" section.

### Strategy

| Pattern | RTO | Ongoing cost | Use |
| --- | --- | --- | --- |
| **Backup and restore: rebuild from code, restore the data** | Hours | Backup storage only | **Base Edition.** Infrastructure as code turns "rebuild" into a command |
| Pilot light: DR hub and data replicas running, compute off | 1–2 hours | DR hub, cross-region read replica | Enterprise Edition component; documented for customers |
| Warm standby: scaled-down prod running in the DR region | Minutes | Roughly a third of prod | Enterprise Edition component; customer option |
| Active-active in two regions | Near zero | Twice prod, plus data conflicts to solve | Out of scope |

### DR environments (Enterprise Edition component)

When the Regional DR Enterprise Edition component is added, the DR region uses the same code as everything else:

```text
terraform/live/
├── hub-dr/      # env.hcl: location = secondary region, address space 10.1.0.0/20
│   ├── 01-network/  02-shared/  03-mgmt-cluster/  04-observability/
└── prod-dr/     # env.hcl: location = secondary region, address space 10.1.48.0/20
    ├── network/  aks/  ingress/  postgres/  storage/  argocd-registration/
```

These folders do not exist in this repository. When enabled:

- Each environment's `env.hcl.stacks` lists the DR stacks. A DR drill or a real disaster builds `hub-dr` and `prod-dr` with `terragrunt run --all -- apply` through the gated workflow.
- `prod-dr/postgres` creates its server with `create_mode = "GeoRestore"` and the prod server's ID as source, so the database comes back from the geo-redundant backup instead of empty.
- The DR region uses its own address space (10.1.0.0/16) so both regions can be peered during a planned move back.
- ArgoCD on the `hub-dr` management cluster bootstraps from the same Git repository and deploys prod's Helm values with a small DR overlay (region, storage endpoints).
- Front Door keeps a second origin pointing at the DR region's gateway, disabled until a failover; enabling it is the cut-over.

### Region failover, step by step

```mermaid
flowchart TB
    D1[Declare the disaster<br/>Service Health confirms the region outage]
    D2[Fail over the state account<br/>customer-initiated, state becomes writable]
    D3[Build hub-dr<br/>gated workflow]
    D4[Build prod-dr<br/>PostgreSQL geo-restored in parallel]
    D5[ArgoCD on hub-dr<br/>deploys add-ons and the workload]
    D6[Media<br/>read the secondary or fail over the account]
    D7[Smoke tests pass<br/>enable the DR origin in Front Door]
    D8[Record actual RPO and RTO<br/>postmortem]

    D1 --> D2 --> D3 --> D4 --> D5 --> D6 --> D7 --> D8

    classDef step fill:#e6f1fb,stroke:#185fa5
    class D1,D2,D3,D4,D5,D6,D7,D8 step
```

Failing back is the same path in reverse, planned and without time pressure: rebuild the primary, replicate the data back (a cross-region read replica of the DR server, then promotion), and switch the Front Door origin again.

## On-premises copy

**Enterprise Edition components: on-premises copy requires VPN Gateway + DNS Private Resolver.** Many firms keep a further copy of their data in their own datacenter: it completes the 3-2-1-1-0 rule (three copies, two kinds of storage, one off-site, one immutable, zero restore errors), survives a compromised Azure tenant, and is the core of an exit strategy, which regulations such as DORA expect from financial firms.

This requires the VPN Gateway and DNS Private Resolver Enterprise Edition components. The VPN Gateway provides the site-to-site tunnel; the DNS Private Resolver lets on-prem machines resolve private endpoint FQDNs. See [Enterprise Components](enterprise-components.md) for the VPN Gateway and DNS Private Resolver playbooks. The engineer's homelab can act as the on-premises peer if a demonstration is ever wanted.

```mermaid
flowchart LR
    subgraph AZ[Azure]
        direction TB
        VPN[VPN Gateway<br/>hub]
        DNS[DNS Private Resolver<br/>on-prem resolves private endpoints]
        PG[(PostgreSQL<br/>private endpoint)]
        BLOB[(Blob: media, state<br/>private endpoint)]
    end
    subgraph DC[Customer datacenter]
        direction TB
        JOBS[Backup jobs<br/>pg_dump · rclone · git mirror]
        S3[(S3 storage<br/>object lock, immutable)]
        RST[Restore target<br/>on-prem PostgreSQL]
        JOBS --> S3 -.-> RST
    end

    VPN <-->|IPsec| JOBS
    JOBS -.->|pulls, read-only| PG
    JOBS -.->|pulls, read-only| BLOB

    classDef az fill:#e6f1fb,stroke:#185fa5
    classDef dc fill:#e1f5ee,stroke:#0f6e56
    class VPN,DNS,PG,BLOB az
    class JOBS,S3,RST dc
```

- **Pull, never push.** Jobs in the datacenter start the copy and read from Azure with read-only rights (a read-only PostgreSQL role, Storage Blob Data Reader). Azure holds no credentials for the datacenter, so a compromised tenant cannot delete or encrypt the copy; object lock stops local deletion before the retention ends.
- **What is copied:** a nightly `pg_dump`, a nightly incremental copy of media, the Terraform state, a daily Git mirror, and signed images replicated to an on-prem registry. Clusters and add-ons are not copied; they rebuild from the Git mirror.
- **Restore test:** the dump is restored into a fresh PostgreSQL and the workload is started against it. Because the platform is application-agnostic, the same workload can run on-prem, which turns the copy into a working exit path.

| Option | Verdict |
| --- | --- |
| Pull with open-source jobs to S3 storage with object lock | **Recommended:** no licences, fits GitOps, uses private endpoints and Azure identities |
| Logical replication to an on-prem PostgreSQL | Later, for a hot exit path; schema changes are not replicated, and a down subscriber holds WAL on the Azure server |
| Commercial backup platform (Veeam, Kasten, Commvault) | The enterprise alternative where one is already in use |
| Azure Data Box | One-off seeding or exit, not a routine |
| Push from Azure into the datacenter | Rejected: Azure credentials could reach the last-resort copy |

Outbound data over the VPN is billed as data transfer; the nightly dump is the main volume. At larger volumes, ExpressRoute is cheaper per GB and more predictable.

## Proving recovery

A backup counts only once a restore from it has been timed. Because the platform is destroyed every evening, most backups cannot live between sessions — so most restore tests run **inside one session**, purposely designed for that. The next subsection names the session that does this.

| Test | Proves | When |
| --- | --- | --- |
| `up` workflow duration, logged every session | The real platform RTO for tier 2 | Every session, automatically |
| Point-in-time restore of dev PostgreSQL to a new server, then switch the connection | The bad-migration runbook | Phase 4, then in every **restore test session** (below) |
| Forced HA failover of prod PostgreSQL | Zone RTO, application reconnect behaviour | Requires `postgres.ha_mode = "ZoneRedundant"` setting; not run until that setting is adopted, recorded as "not tested" |
| Restart of the Base Edition PostgreSQL server under load | Application reconnect behaviour | Phase 6 game-day |
| Delete and restore media blobs through versioning and soft delete | Accidental deletion recovery | Phase 5; re-run in every **restore test session** |
| Restore a namespace from Azure Backup for AKS into a fresh cluster | Workload backup works at all | Phase 6; only in a **restore test session** |
| Region DR drill: build `hub-dr` and `prod-dr` from code, geo-restore PostgreSQL, cut over Front Door | Regional RTO and RPO end to end | **Not run in this project**; documented for customers, recorded as "not tested" in the results file |
| Restore Terraform state from an earlier blob version | Tier 0 recovery | Phase 1, then each release (state is persistent, so this one is cross-session) |

Each test writes its measured RPO and RTO into `docs/dr/results.md`. A target that has never been measured is marked as such.

### The restore test session

Point-in-time restore, Azure Backup for AKS and weekly `pg_dump` all assume the backed-up resource is running when the backup is taken *and* when the restore is tried. In Base Edition the platform is destroyed every evening, so none of those three runs between sessions. A dedicated **restore test session**, scheduled monthly (or before any release that changes a backup setting), is the one place these tests are run end to end. It is a normal `up.sh all` session with a different playbook and a longer wall clock:

```mermaid
flowchart TB
    R1[up.sh all<br/>about 10 min]
    R2[Seed PostgreSQL<br/>known fixture dataset, 2 min]
    R3[Record t0 for PITR]
    R4[Wait 10 min<br/>enough for PITR history]
    R5[Simulate a bad migration<br/>DROP TABLE, 1 min]
    R6[Trigger PITR to a new server<br/>at t0, 5–10 min]
    R7[Switch connection secret<br/>verify app recovers, 5 min]
    R8[pg_dump prod to Blob<br/>once per restore-test session, 2 min]
    R9[Azure Backup for AKS<br/>force one backup + namespace restore, 20–30 min]
    R10[Media: delete, restore via versioning + soft delete, 2 min]
    R11[Record every RPO/RTO<br/>docs/dr/results.md]
    R12[down.sh]

    R1 --> R2 --> R3 --> R4 --> R5 --> R6 --> R7 --> R8 --> R9 --> R10 --> R11 --> R12

    classDef step fill:#e6f1fb,stroke:#185fa5
    class R1,R2,R3,R4,R5,R6,R7,R8,R9,R10,R11,R12 step
```

Honest caveats, written down so the results file does not overstate:

- **The PITR window tested is not 7 days.** In a restore test session the PITR window tested is the 10 minutes between `R3` and `R5`, not the 7-day retention. "PITR works at the API level" is the claim; "PITR data survives 7 days" is a vendor claim on top.
- **The Backup vault lifetime is one session.** The vault is created and destroyed in the same session, with one forced backup and one restore, so the test proves the mechanism and the `prod/backup` stack; it does not prove cross-session persistence. An Enterprise Edition prod vault would be persistent (geo-redundant, immutable, locked) and the same test would run across two sessions days apart — that is the customer upgrade path.
- **`pg_dump` is "once per restore test session", not weekly.** Base Edition does not have a prod that lives through a week. The dump runs during the restore test session only, and `docs/dr/results.md` records the date — a reviewer seeing the gap between runs understands why. In an Enterprise Edition prod the dump is a real weekly cron (`CronJob` in the `prod/backup` namespace).
- **The hub runner does all of it.** The session runs from the hub runner's workflow; no interactive steps, so the whole playbook can be re-run by replaying the workflow.

Cost per restore test session is about one normal session at €1.27/hour for roughly 2 hours (the extra 20–30 min for the Backup-for-AKS cycle is the slowest part), so about €2.50–3.00 per run, well inside the Base Edition budget.

## Monitoring backups

- Azure Monitor alerts (see [Observability](12-observability.md)) for failed backup jobs, missing backups (no successful backup in 26 hours), and vault soft-delete events.
- A weekly operations check reviews the Azure Business Continuity Center view of all protected items.
- Conftest rules in `policy/backup.rego` fail a PR that creates prod PostgreSQL with `ha_mode = "ZoneRedundant"` without geo-redundant backup or with retention under 35 days, prod storage below ZRS when that is the setting, or any storage account without soft delete. Azure Policy checks the same settings in Azure (see [Governance](04-governance-enterprise-layer.md)).

## In the Base Edition build

- Base Edition data is synthetic and recreated each session, so most sessions need protection against mistakes **within a session**, not across sessions. Built-in backups are deleted with their resources at teardown, which is acceptable.
- Cross-session proofs — PITR, Azure Backup for AKS, weekly `pg_dump` — run in a dedicated **restore test session** (see Proving recovery) that is scheduled monthly and lasts about 2 hours. The Backup vault and the `prod/backup` stack are excluded from the deployment list on normal sessions and included only in a restore test session.
- **Vault soft delete is off in Base Edition and immutability is never locked.** Soft-deleted backup data cannot be purged before its retention ends, and a locked immutable vault cannot be deleted until its retention runs out; either would keep billing and make `down.sh` fail. The vault name carries a per-build suffix. Soft delete "On" or "AlwaysOn" and locked immutability are Enterprise Edition prod settings, documented in the runbook.
- Geo-redundant backup is set by `postgres.geo_backup` in `env.hcl.settings`; it is off in Base Edition dev and enabled in prod when that setting is adopted.
- `pg_dump` runs during the restore test session only, not on a weekly `CronJob` — Base Edition has no prod that lives through a week. An Enterprise Edition prod runs it on a real weekly `CronJob` in the `prod/backup` namespace.

## Phases

| Phase | What gets built | Proves |
| --- | --- | --- |
| 1 | Region ADR, including the provisioning checks and a fallback region; data inventory and recovery targets as an ADR; state account RA-GZRS with versioning, soft delete and delete lock; storage module defaults defined | State restore from an earlier version |
| 2 | Azure Policy audits for backup settings (geo-backup on prod PostgreSQL when `postgres.geo_backup = true`, Key Vault purge protection, storage soft delete); Conftest backup rules | Non-compliant changes fail the PR |
| 3 | Key Vault soft delete and purge protection; ACR Premium; monitoring storage ZRS with lifecycle rules; audit storage with an immutability policy; the `up` workflow logs its duration | First measured platform RTO |
| 4 | Dev PostgreSQL with 7-day point-in-time restore; dev media soft delete; `Premium_ZRS` storage class for stateful volumes | First restore: dev PostgreSQL to a new server |
| 5 | Prod PostgreSQL (Burstable, 7-day point-in-time restore); delete locks; prod media with versioning, soft delete and point-in-time restore; Backup vault (immutability not locked, soft delete off) | Media deletion recovery |
| 6 | Azure Backup for AKS for stateful namespaces (vault created and destroyed in the restore test session); `pg_dump` script and the restore test session playbook; backup alerts; one full restore test session end to end with postmortem. Documented only (Enterprise Edition component): the region failover runbook, the `hub-dr` and `prod-dr` design | Namespace restore into a fresh cluster; all in-region targets measured in one restore test session |

## Rules

- Rebuild what is code, back up only what is data. Nothing in Git gets a backup job.
- Every data store states its tier, RPO and RTO in its module's README; a store without them is not done.
- PostgreSQL with zone-redundant HA and geo-redundant backup: neither can be changed after the server is created, so a customer build that needs them sets `postgres.ha_mode = "ZoneRedundant"` and `postgres.geo_backup = true` from day one.
- One Key Vault per region and environment; DR never depends on Microsoft-initiated Key Vault failover.
- Azure Backup for AKS is the only Kubernetes backup tool, and only for stateful namespaces.
- Persistent volumes in Enterprise Edition prod use zone-redundant disks (`Premium_ZRS`).
- No Backup vault runs with always-on soft delete or locked immutability in this project.
- A recovery target counts only after a timed restore; results go into `docs/dr/results.md`. Cross-session backups (PITR, Backup for AKS, `pg_dump`) are proven in a dedicated restore test session, not in normal sessions.
- Regional DR is designed and documented, not built or drilled in this project; its targets are marked as design targets.

**Interview answer:** "How do you do backup and disaster recovery for this platform?" By separating code from data. Everything in Git, from clusters to dashboards, is rebuilt by Terragrunt and ArgoCD, and every session measures how long that takes, so the platform's recovery time is a number, not a hope. In Base Edition, data gets point-in-time restore for PostgreSQL, versioned Blob storage with soft delete, a geo-redundant Terraform state account and Azure Backup for AKS, and every one of those targets is backed by a timed restore in the DR results file. Upgraded settings in `env.hcl` add zone-redundant HA, geo-redundant backup set at creation and RA-GZRS media. Regional DR is an Enterprise Edition component designed as backup and restore: `hub-dr` and `prod-dr` env.hcl entries build a second hub and prod in the paired region from the same code, geo-restore the database and switch Front Door. I documented it rather than building it, to keep the project inside its budget, and I wrote down the one trap a customer must not miss: geo-redundant backup can only be chosen when the server is created. I chose West Europe and North Europe because Germany West Central's pair is a restricted region, and I checked that my subscription could actually create each service there before committing.

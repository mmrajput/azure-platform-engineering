# ADR 0021 — Base Edition prod PostgreSQL on General Purpose with zone-redundant HA

- **Status:** Accepted
- **Decided by:** Mahmood Rajput, 2026-12-31
- **Applies to:** the prod PostgreSQL Flexible Server in Base Edition: `prod/postgres`, the prod `env.hcl` settings, the budget guard, the prod PostgreSQL `require-*` policies.
- **Requirement IDs:** FR-05 (PostgreSQL for workloads), FR-08 (protection against accidental deletion, bad migrations and failures, with timed restore targets), NFR-02 (RTO per data tier), NFR-03 (RPO per data tier), NFR-07 (data retention), CON-03 (€500 hard budget).
- **Relates to:** [ADR 0001](0001-base-and-enterprise-editions.md) point 8 (budget guard; this ADR amends it, see below), [ADR 0016](0016-sandbox-region-sweden-central.md), [06-deployment-control.md](../architecture/06-deployment-control.md), [13-storage-backup-dr.md](../architecture/13-storage-backup-dr.md), [14-cost-estimate.md](../architecture/14-cost-estimate.md), spike [SA-02](../review/spikes/SA-02.md).

Revised 2026-12-31: the media bullet in Consequences points to [ADR 0022](0022-prod-media-zone-redundant-storage.md); decision unchanged.

## Decision

Base Edition prod PostgreSQL uses **General Purpose `GP_Standard_D2ds_v5`, zone-redundant HA, geo-redundant backup and 35-day retention**. Dev stays on Burstable `B_Standard_B1ms`, single zone, 7-day retention. The design contradicted itself before: the prod `env.hcl` in `06` and the sizing table in `01` said General Purpose, while `04`, `13`, `14`, the register and one sentence in `06` said Burstable, and the budget guard denies exactly the General Purpose configuration.

**Reasons.** The forced failover gives real evidence for the NFR-02 zone RTO. Prod shows the configuration a customer would run. Geo-redundant backup must be set at creation. The extra cost is small, because prod runs only for hours. Avoiding a later upgrade is not a reason: prod is a new server in every session. What is known about upgrades: zone-redundant HA can be enabled on an existing General Purpose server ([Microsoft Learn](https://learn.microsoft.com/azure/postgresql/high-availability/concepts-high-availability)), only geo-redundant backup is fixed at creation, and whether Burstable can be changed in place to General Purpose is open until SA-02 runs.

**Cost.** Azure Retail Prices API, Sweden Central, EUR, run by the engineer on 2026-12-31 (148 items). Compute is €0.0852 per vCore hour, so the primary and the standby (4 vCores; Microsoft bills v5 servers with HA at twice the quantity, [Microsoft Learn](https://learn.microsoft.com/azure/postgresql/flexible-server/how-to-configure-high-availability)) cost €0.341 per hour. Storage is €0.1248 per GB per month, which is €0.011 per hour for 32 GB on each server; that the standby's storage is billed like the primary's is an assumption. Backup is €0.0939 per GB per month. Flexible Server has no separate geo-redundant price: Microsoft bills ((2 × local backup size) − provisioned storage) × the backup price, so it is free while local backups stay under 16 GB ([Microsoft Learn](https://learn.microsoft.com/azure/postgresql/backup-restore/concepts-backup-restore)). The total is **€0.352 per hour**, €3.52 for a 10-hour session, about €0.33 per hour more than Burstable B1ms with 32 GB. The restore test adds about €0.18 per hour for a second server without HA.

**Policy.** The prod PostgreSQL `require-*` policies (zone-redundant HA, geo-redundant backup, 35-day retention) switch from Audit to Deny, as `06` requires when a setting is adopted. The other `require-*` rules keep their effect. The budget guard denies General Purpose with zone-redundant HA, so prod needs one exception:

- The PostgreSQL rule moves into its own policy assignment, because `notScopes` applies to a whole assignment. Only that assignment excludes the resource group `rg-prod-postgres`, which `_global/foundation` creates, so the scope exists before `_global/governance` assigns the policy. The other guard rules still apply there.
- A second Deny policy on `rg-prod-postgres` allows only `GP_Standard_D2ds_v5`, so the exclusion does not permit larger sizes.
- Both are mirrored in the Conftest rules described in [07-testing.md](../architecture/07-testing.md).
- Compared and rejected: a time-boxed exemption (it lapses, and then any update to the prod server is denied until someone renews it), and a tag-based rule (the person who deploys sets the tag). An exemption limited to one rule through `policyDefinitionReferenceIds` is the alternative if visibility matters more than permanence: exempted scopes appear in the compliance view, excluded scopes do not.
- This amends ADR 0001 point 8 in two places: one permanent, named scope exclusion is allowed when an ADR decides it, and "Base Edition prod is deliberately single-zone and Burstable" no longer holds for PostgreSQL.

**Rejected:** staying on Burstable (prod would not show a customer configuration, geo-redundant backup would not be set, and the failover could not be tested) and General Purpose without HA (there would be no failover to test).

## Consequences

- Open checks were run by the engineer on 2026-12-31 in `swedencentral`: `ZoneRedundantHa`, `GeoBackup` and `ZoneRedundantHaAndGeoBackup` are Enabled and `OfferRestricted` is Disabled; `Standard_D2ds_v5` is offered in zones 1, 2 and 3 with HA modes `SameZone` and `ZoneRedundant`; PostgreSQL quota used / limit is `cores` 0 / 24, `standardDDSv5Family` 0 / 4, `standardBSFamily` 0 / 8.
- **Quota:** the primary and the standby use all 4 `standardDDSv5Family` vCPUs. A point-in-time restore creates a second server of the same size, so the restore test needs at least 6. Request 8 for `standardDDSv5Family` before phase 5.
- **A forgotten prod session** is the dominant risk: €8.44 a day, about €253 in 30 days, half of the €500 limit. The evening leftover-resources workflow, the €450 budget alert and the `down` workflow detect it; the prod destroy workflow, which removes delete locks first, recovers from it.
- Prod is destroyed after each session and its backups normally go with it, so 35-day retention is configured but not exercised. A geo-restore test needs at least one hour after server creation. The failover test runs only after the server reports HA as healthy, and is planned in `13`.
- If an apply fails on the SKU, HA, quota or a guard denial, check the state and the resource group before retrying. If the guard exclusion is removed or widened to `rg-prod-*`, or the SKU policy is missing, the Conftest guard tests fail in the PR.
- Spike SA-02 stays in phase 1, but Base Edition prod no longer depends on its answer. It still matters for a customer who starts on Burstable and for the register rows on tier and HA. The spike file is not edited.
- Prod media storage is not covered here: the prod `env.hcl` set `RA-GZRS`, which the guard denies outside the state resource group. [ADR 0022](0022-prod-media-zone-redundant-storage.md) decides it: ZRS in Base Edition prod.
- Step B (AB#111) aligns `01`, `04`, `06`, `07`, `13`, `14`, `19` and the register in `enterprise-components.md` with this decision, and adds one Revised line to ADR 0001 that points here.

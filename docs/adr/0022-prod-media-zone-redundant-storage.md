# ADR 0022 — Base Edition prod media storage on ZRS

- **Status:** Accepted
- **Decided by:** Mahmood Rajput, 2026-12-31
- **Applies to:** the prod media storage account in Base Edition: the `blob.prod_media_redundancy` setting in the prod `env.hcl`, the `pg_dump` export account, the zone-redundant SKU rule for prod storage.
- **Requirement IDs:** FR-08 (protection against accidental deletion, bad migrations and failures, with timed restore targets), NFR-03 (RPO per data tier), CON-03 (€500 hard budget).
- **Relates to:** [ADR 0001](0001-base-and-enterprise-editions.md) points 6 and 8 (creation-time decisions, budget guard), [ADR 0021](0021-prod-postgresql-general-purpose.md) (the same zone-failure reasoning for PostgreSQL), [06-deployment-control.md](../architecture/06-deployment-control.md), [13-storage-backup-dr.md](../architecture/13-storage-backup-dr.md), [14-cost-estimate.md](../architecture/14-cost-estimate.md), the Prod media blob redundancy row in [enterprise-components.md](../architecture/enterprise-components.md).

## Decision

Base Edition prod media storage uses **ZRS**: `blob.prod_media_redundancy = "ZRS"` in the prod `env.hcl`. Dev media stays on LRS. Enterprise Edition uses **RA-GZRS**. The design had no single answer before: `01` and `13` said LRS was the Base Edition default, the prod `env.hcl` in `06` said RA-GZRS, and the budget guard denies RA-GZRS outside the state resource group.

**Reasons.** ZRS survives the loss of a zone, as prod PostgreSQL does under ADR 0021: data is written synchronously to three zones, so a zone failure loses nothing. It needs no budget guard exception, because the guard denies RA-GZRS and not ZRS. Prod media is destroyed after each session, so a copy in a second region would protect data that lives for hours. Moving to RA-GZRS later is a settings change, not a rebuild: Microsoft lists ZRS to RA-GZRS as a change made in the portal, PowerShell or CLI, with a one-time egress charge for the geo copy ([Microsoft Learn](https://learn.microsoft.com/azure/storage/common/redundancy-migration), the page the register already cites).

**Cost.** Azure Retail Prices API, Sweden Central, EUR, General Block Blob v2, Hot tier, read on 2026-12-31. ZRS is €0.0210 per GB per month and LRS is €0.0168, so ZRS costs 25% more per GB: for 100 GB, €2.10 against €1.68, about €0.42 a month. Prod media lives for one session, so the real difference is smaller still.

**Given up.** The copy in a second region. If the region is lost while the account exists, prod media is lost with it. The 15-minute media RPO from the RA-GZRS secondary moves to the Enterprise Edition column of NFR-03.

**Rejected:**

- **LRS:** no zone protection, and leaving it later is a conversion, not a setting change. Microsoft states there is no SLA for completion of a conversion, and a customer-initiated conversion typically begins within 72 hours.
- **GRS:** the second copy is in another region, but a zone failure in the primary region still needs a failover to the second region.
- **RA-GZRS in Base Edition:** it needs a budget guard exception, and the second region adds no value for data that is destroyed after each session.

## Consequences

- **NFR-03:** the Base Edition column states RPO 0 for a zone failure (ZRS) while the account exists, that prod media is destroyed after each session, and that there is no copy outside the region. The Enterprise Edition column keeps the 15-minute media RPO from the RA-GZRS secondary.
- **Guard:** no exception is added. The guard still denies RA-GZRS outside the state resource group, so a customer upgrade to RA-GZRS is an explicit decision.
- **Policy:** the zone-redundant SKU rule, as it applies to prod storage, switches from Audit to Deny, as `06` requires when a setting is adopted, and is mirrored in Conftest. `04` and `13` name the zone-redundant SKU rule and a Conftest check for prod storage, but no separate storage policy; the alignment step checks which one applies.
- **`pg_dump` exports** are their own row in `13` and follow the same setting: ZRS in Base Edition prod, RA-GZRS in Enterprise Edition.
- **Register:** the Prod media blob redundancy row in `enterprise-components.md` described LRS to GRS to RA-GZRS as the only path. The corrected path is ZRS to RA-GZRS as a settings change with a one-time egress charge. A customer who started on LRS would need an LRS to ZRS conversion first, and Microsoft requires waiting at least 24 hours after that conversion before moving ZRS to GZRS.
- **Cost estimate:** `14` prices blob storage as LRS (€2.77 for 100 GB, West Europe calculator). The ZRS delta above is not added to the 24/7 table, because prod media lives for one session.
- AB#113 aligns `00` (NFR-03), `01`, `04`, `06`, `11`, `13`, `22` and the register in `enterprise-components.md` with this decision, and adds a Revised line to ADR 0021 whose media bullet now points here.

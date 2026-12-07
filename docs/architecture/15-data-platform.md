# Data Platform (Enterprise Edition component)

**Enterprise Edition component, optional.** Documented, built per customer requirement. A customer adds it when people need reports and analysis on shop data and those queries must not run against the production database. The module interface spec and plug-in effects are in [Enterprise Components](enterprise-components.md) under "Data Platform".

**Summary:** prod PostgreSQL is copied continuously into Microsoft Fabric with **Fabric mirroring**, a managed change-data-capture (CDC) feature that needs no pipeline code. The copy lands in **OneLake**, Fabric's built-in data lake, so there is no separate ADLS Gen2 account. It is modelled in a lakehouse and reported in **Power BI**. **Microsoft Purview Unified Catalog** records what data exists, who owns it and which columns hold personal data. Running 24/7 in West Europe it costs about **€340–410 a month in Azure**, plus Power BI Pro licences for every report user.

## Is a data platform needed at all?

Start with the simplest option that meets the requirement.

| Option | What it is | When it is enough |
| --- | --- | --- |
| 1. Power BI on the PostgreSQL read replica | Reports query the Enterprise Edition read replica directly | One source, a handful of reports, no history beyond what the shop keeps. No new platform to run |
| 2. **Fabric with mirroring (this design)** | A near-real-time copy in OneLake, modelled for reporting | Several sources to join, history and snapshots, analysts who need SQL or notebooks, or reports that would load the replica too much |
| 3. Full lakehouse (Iceberg, Trino, Spark on AKS) | Self-run open table formats and query engines | Multi-cloud or open-format requirements, or data volumes and teams large enough to staff it. Over-engineered for this shop |

Option 1 is the default answer in an interview. Option 2 is documented here because it is the Azure-native step up and shows how the platform's network, identity and governance extend to data.

## Architecture

```mermaid
flowchart LR
    subgraph PRODSUB[sub-prod]
        PG[(PostgreSQL Flexible Server<br/>General Purpose, zone-redundant<br/>PostgreSQL 17, managed identity)]
    end
    subgraph DATASUB[sub-data · data spoke 10.0.64.0/20]
        PE[Private endpoint<br/>to prod PostgreSQL]
        GW[VNet data gateway<br/>delegated subnet]
        CAP[Fabric capacity F2<br/>West Europe]
        PV[Purview account]
    end
    subgraph FABRIC[Fabric workspaces]
        MIR[Mirrored database<br/>OneLake, bronze]
        LH[Lakehouse<br/>silver and gold]
        SM[Semantic model<br/>Direct Lake]
        BI[Power BI reports]
    end
    PG -.->|logical replication| PE --> GW --> MIR --> LH --> SM --> BI
    CAP -.->|runs| FABRIC
    PV -.->|scans, catalogues| FABRIC
    PV -.->|scans| PG
```

- **Bronze:** the mirrored database, an exact copy of the selected PostgreSQL tables as Delta tables.
- **Silver and gold:** cleaned and pseudonymised tables, then business tables such as orders per day and revenue per product. They are built with notebooks or SQL in the lakehouse, and the code lives in Git through Fabric's Git integration.
- **Reports:** a semantic model in Direct Lake mode reads the gold tables without importing them, so reports are fresh without scheduled refreshes.

## Decision 1: how data leaves PostgreSQL (CDC)

| Criterion | **Fabric mirroring** | Incremental copy (Data Factory or Fabric copy job) | Debezium with Event Hubs (Kafka) on AKS |
| --- | --- | --- | --- |
| Freshness | Near real time | Minutes to hours, on a schedule | Seconds |
| Code to write and run | None: enabled in the portal or API | Pipelines, watermarks, schedules | Kafka Connect on AKS, connectors, schemas, sink to OneLake |
| Deletes and updates | Replicated | Only with soft-delete columns or full reloads | Replicated |
| Extra running cost | Replication is not listed as a charge; mirrored storage is free up to 2 TB on F2 | Activity runs and capacity | Event Hubs namespace, AKS nodes for Kafka Connect |
| Other consumers of the change stream | No: Fabric only | No | Yes: any service can subscribe |
| On-call burden | Low | Medium | High |

**Decision: Fabric mirroring.** It is the boring option. Microsoft runs the replication, deletes are handled, and there is no new component on the clusters.

**When to choose Debezium instead:** other services, not only analytics, need the change events in real time (for example search indexing or an event-driven order service), or the target is not Fabric.

**What mirroring requires from the source.** Each item is a change to the Enterprise Edition PostgreSQL design:

- **Compute tier:** General Purpose or Memory Optimized. Burstable is not supported, which is one reason Base Edition cannot show this.
- **Version:** PostgreSQL 14 to 18 are supported. Pin **17 or later**: only then does mirroring continue automatically after a zone-redundant HA failover. On older versions someone must re-establish it by hand.
- **Identity and replication:** the server's system-assigned managed identity enabled and primary; logical replication parameters set (the portal's Fabric mirroring page sets them); a database role that owns the mirrored tables.
- **Lifecycle:**
  - each database can be mirrored to only one Fabric item
  - after a point-in-time restore, mirroring must be configured again on the new server
  - before a major version upgrade, disable mirroring and re-enable it afterwards
- **Load on prod:** the initial snapshot raises CPU and IOPS on the primary. Run it outside shop peak hours.

## Decision 2: where the data is stored

**Decision: OneLake only. The separate ADLS Gen2 account is dropped.**

- **One copy, not two:** mirroring writes into OneLake. A separate ADLS account would be a second copy with its own private endpoint, lifecycle rules, RBAC and backup, adding cost and work with no benefit.
- **Storage is mostly free:** mirrored storage is free up to the capacity size in TB (2 TB on F2), and beyond that is €0.0215 per GB-month in West Europe. Silver and gold tables are billed as normal OneLake storage, a few euros at this data size.

**When to keep ADLS Gen2:** other engines outside Fabric (Databricks, Synapse Spark, a partner) must read the files in a storage account the customer controls, or customer-managed keys on that storage are required. Fabric then reads it through a OneLake **shortcut** instead of copying it.

**Residency:** OneLake data is stored in the capacity's region, West Europe. Some Fabric tenant metadata stays in the tenant's home region; check that region if a customer requires all data in one country.

## Decision 3: governance and access

Mirroring does **not** carry PostgreSQL permissions into Fabric, so access has to be designed again on the Fabric side.

| Concern | Control |
| --- | --- |
| Who can see what | Workspace roles assigned only to Entra groups, never to individuals. Bronze, which holds raw personal data, sits in its own workspace for data engineers; silver and gold sit in a separate workspace for analysts |
| Row and column limits | Row-level and column-level security on the lakehouse SQL analytics endpoint; row-level security in the semantic model for report users |
| Personal data (DSGVO) | Mirror only the tables reporting needs. Pseudonymise names, e-mail addresses and street addresses in silver; gold contains no direct identifiers |
| Right to erasure | A deletion in PostgreSQL replicates to bronze automatically. Silver and gold are rebuilt from bronze on each run, so the deletion flows through. Delta file retention is kept short (7 days) so deleted rows do not survive in old files |
| Catalogue and lineage | **Purview Unified Catalog** scans the Fabric tenant and the PostgreSQL server: data owners, a business glossary, sensitivity classification of personal-data columns, and lineage from PostgreSQL to report. This is the evidence for the DSGVO record of processing activities |
| Data quality | Purview data quality rules on the few gold tables that finance relies on (optional) |
| Admin access | Fabric admin and capacity admin roles through PIM, like every other admin role in [Security](11-security.md) |

**Purview: essential or optional?** Essential for a regulated customer, or any customer that must show where personal data is and who uses it. Optional for a small shop, where the documented table list and workspace roles are enough.

## Network and security

- **Path to PostgreSQL:** prod PostgreSQL stays private. A **VNet data gateway** runs in a delegated subnet of the data spoke (`10.0.64.0/20`, already reserved), and reaches the server through a private endpoint in the same spoke. Public access on the database stays off. The gateway is a Microsoft-managed service, so there are no VMs to patch.
- **Inbound to Fabric:** Fabric is a SaaS service outside the VNets, and users reach it with Entra ID sign-in and Conditional Access. Two Private Link options can restrict it further:
  - **tenant-level Private Link:** blocks public access to the whole Fabric tenant, which affects every Fabric user in the company
  - **workspace-level private links:** the narrower option. As of November 2026, workspace-level private links for Fabric were in preview — confirm GA status and tenant-level scope before building.
- **Encryption:** at rest by Microsoft-managed keys by default. Customer-managed keys for Fabric workspaces: check availability if the customer requires them.
- **Audit:** Fabric activity events flow to Purview Audit and can be exported to the Log Analytics workspace and Sentinel with the other security logs.

## Operations: how it fails, how we know, how we recover

| Failure | Detection | Recovery |
| --- | --- | --- |
| **Mirroring stops while the replication slot stays open.** PostgreSQL keeps all WAL for the slot, so prod storage fills up. This is the most serious risk, because it endangers the shop database | Azure Monitor alerts on PostgreSQL storage used and on replication lag; mirroring status in the Fabric monitoring hub | Restart mirroring. If it cannot recover quickly, drop the mirror so the slot is released; the shop matters more than the reports. Storage autogrow on the server buys time |
| HA failover on PostgreSQL | Azure Resource Health event | Automatic on PostgreSQL 17 and later; on older versions re-establish mirroring (runbook) |
| Capacity overloaded (throttling) | Fabric Capacity Metrics app; alert on sustained utilisation | Spread heavy jobs out of business hours, or scale F2 to F4 (a resize, not a rebuild) |
| Capacity paused, by accident or to save money | Reports and mirroring stop; mirrored storage starts to be billed | Resume. Pausing is only safe when nobody needs fresh data |
| Bronze lost or corrupted | Mirroring errors, missing tables | Re-initialise the mirror: a new snapshot from PostgreSQL |
| Silver or gold wrong after a bad change | Data quality rules, report owners | Revert in Git and re-run the transformations |

Recovery needs no backup of the data platform itself: everything is rebuilt from PostgreSQL and Git. Recovery tier 2 in [Storage, Backup and DR](13-storage-backup-dr.md).

## Cost (West Europe, pay-as-you-go, 24/7)

| Line | Per month | Source and assumptions |
| --- | --- | --- |
| Fabric capacity F2 | €288 | €0.1975 per capacity-unit hour × 2 × 730 hours (Retail Prices API). F4 doubles it to €577 |
| Mirroring | €0 | Replication is not listed as a capacity charge; storage is free up to 2 TB on F2. Queries on the mirror use the F2 capacity. **Not independently verified against the Microsoft pricing page for this subscription's tenancy; re-check at `learn.microsoft.com/fabric/database/mirrored-database` before quoting.** |
| VNet data gateway | €0 extra *(not verified)* | Assumed to run on the F2 capacity, not as a separate charge. **Not verified: the on-prem data gateway is explicitly listed as free, but the VNet data gateway's pricing page did not confirm this for a non-trial capacity at the time of writing.** Confirm at `learn.microsoft.com/fabric/security/security-vnet-data-gateway-overview` before quoting a customer. |
| OneLake storage, silver and gold, tens of GB | under €5 | Hot-tier price not confirmed |
| Purview Unified Catalog: about 100 governed assets | €44 | €0.0148 per governed asset per day (Retail Prices API) |
| Purview data quality: 2–5 processing units a month | €27–67 | €13.47 per Basic data governance processing unit (Retail Prices API); optional |
| **Total in Azure** | **€340–410** | |
| Power BI Pro, 10 users (outside Azure) | about €125 | $14 per user per month, annual commitment. Below F64, every report viewer needs Pro, not only authors |

- **Reservation:** a one-year reservation on the capacity costs €171 a month instead of €288. Worth it once the platform runs all year.
- **F64 instead of Pro licences:** from F64 upwards, viewers need no paid licence. F64 costs about €5,500 a month with a reservation, so it pays off only from roughly 400 report viewers.
- **Replaces:** the earlier Enterprise Edition row "Fabric F2 + Power BI, €270–360", which assumed a separate ADLS account and a US price.

## Essential and optional parts

| Component | When the data platform is in scope |
| --- | --- |
| Fabric capacity, mirroring, OneLake, lakehouse, Power BI | Essential |
| VNet data gateway and private endpoint | Essential, because prod PostgreSQL is private |
| Workspace split, Entra groups, row-level and column-level security, pseudonymisation in silver | Essential |
| Alerts on PostgreSQL storage and replication lag | Essential: protects the shop database |
| Purview Unified Catalog | Essential for regulated customers; optional otherwise |
| Purview data quality, OneLake BCDR copy, a capacity reservation, tenant or workspace Private Link | Optional |
| Debezium with Event Hubs, ADLS Gen2 with shortcuts | Optional; only for the cases named above |

## In this project

Nothing here is built; it is an Enterprise Edition component like everything else in [Roadmap](17-roadmap-extensions.md). To demonstrate it once, two things would be needed, and moving it into the build is an ADR:

- **A Fabric trial capacity:** free for 60 days.
- **One session with the dev PostgreSQL server switched to General Purpose:** Burstable cannot be mirrored.

**Interview answer:** "How would you add analytics without slowing down the shop?" Analytics never queries the production database. If a read replica and Power BI are enough, that's the answer. If not, Fabric mirroring copies prod into OneLake in near real time with no pipeline code, over a private gateway. The data is modelled in bronze, silver and gold, with personal data pseudonymised before analysts see it, and Purview shows where every column comes from. The one risk to manage is the replication slot, because a stalled mirror can fill the production disk, so there's an alert and a runbook for it.

**Sources (checked 26 November 2026):**

- Microsoft Learn: Fabric mirroring for Azure Database for PostgreSQL, overview and limitations pages
- Azure Retail Prices API, West Europe, EUR: Fabric capacity and Purview meters
- Microsoft Power BI pricing page

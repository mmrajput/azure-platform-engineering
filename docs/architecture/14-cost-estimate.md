# Azure Platform Cost Estimate (EUR)

*Owner: Mahmood Rajput · Status: planned · ADRs: [0003](../adr/0003-persistent-key-vault.md), [0006](../adr/0006-acr-session-scoped-ghcr-upstream.md), [0010](../adr/0010-delivery-scope.md) · Requirements: CON-03, CON-05, FR-09, NFR-10*

Only Base Edition components are deployed (see the catalog in [Overview](01-overview.md)), and they are destroyed after each session, so nothing runs 24/7. The full Base Edition (hub, dev and prod) costs about **€1.60 per hour**, or €1.94 with Bastion and Defender for Containers switched on. Building the platform to phase 4, recording it, running the restore test sessions, recording the one promotion walkthrough and running 10 to 20 live sessions costs roughly **€192–412 in Azure charges**, inside the €500 hard limit with €88 of margin at the top of the band. The Base Edition left running by mistake would cost about €1,170–1,420 per month. Each Enterprise Edition component has its own add-on cost documented below; the full set running 24/7 would cost a customer about **€5,260–7,500 per month at [NFR-04](00-requirements.md) load targets** (500 req/s catalog / 50 req/s cart and checkout normal, 5–10× peak). Platforms outside this load envelope require a different architecture; see [Capacity and design ceiling](01-overview.md#capacity-and-design-ceiling) in Overview.

## Assumptions

- Base Edition prices come from the Azure Pricing Calculator on 26 November 2026: West Europe, pay-as-you-go, EUR (the calculator used 1 USD = €0.90). The one exception is spot, which the calculator cannot price; its rate is from Microsoft's Retail Prices API (Linux D2as v5 Spot, €0.0190 per hour, which can change). Prices are list prices, not quotes. The calculator suggested Sweden Central as cheaper than West Europe; that is checked for the node sizes in [Sweden Central check](#sweden-central-check-ab60) (region choice is in [Storage, Backup and DR](13-storage-backup-dr.md)).
- All environments run in one subscription. Which stacks are deployed per environment is defined in [Deployment Control](06-deployment-control.md).
- A **session** is 10 billed hours: about 1 to apply, 8 of work, 1 to destroy. Most meters bill per hour, and a partial hour counts as a full hour.
- A **live session** is a walkthrough of the running platform for stakeholders; it runs inside a normal working session.
- Azure DevOps (Boards only) and GitHub (free Actions allowance) cost €0. Claude model usage is billed outside Azure and capped on the Claude account.

## Billing rules for on-demand use

- Billing starts when a resource is created, not when traffic flows. An idle NAT Gateway or Bastion costs the same as a busy one.
- Destroy instead of stopping. Stopped databases and clusters still bill for storage and disks. `down.sh` removes everything except `terraform/bootstrap` and the `_global` layer.
- Delete locks on prod data and Backup vault soft delete can make a destroy fail while the meter keeps running. `down.sh` handles both — removing prod locks and running the Backup vault with soft delete off — and fails loudly if anything is left. Key Vault is in the persistent layer and never reached by `terragrunt destroy` (see [ADR 0003](../adr/0003-persistent-key-vault.md)).

## Sweden Central check (AB#60)

[ADR 0016](../adr/0016-sandbox-region-sweden-central.md) moved the sandbox to Sweden Central and left two facts open. Both were read on 2026-12-27. Requirements: CON-03, NFR-10.

**Price difference (approximate).** Source: Azure Retail Prices API (`prices.azure.com/api/retail/prices`), EUR, Linux, pay-as-you-go, read 2026-12-27. List prices can change.

| SKU | Sweden Central | West Europe | Difference |
| --- | --- | --- | --- |
| D2as v5, on-demand | €0.0839/h | €0.0948/h | about 11% cheaper |
| D2as v5, spot | €0.0155/h | €0.0193/h | about 20% cheaper |
| D2s v5, on-demand | €0.0930/h | €0.1048/h | about 11% cheaper |
| D2s v5, spot | €0.0172/h | €0.0194/h | about 11% cheaper |

For three system nodes and two spot nodes this is roughly €0.04 per hour, or €0.40 per 10-hour session, in favor of Sweden Central. The region move does not raise cost for compute. Other services (PostgreSQL, Application Gateway for Containers, disks) were not compared.

The on-demand West Europe figure above (€0.0948) differs from the €0.0848 used in the Pricing Calculator lines of this file and in [Deployment Control](06-deployment-control.md). The engineer could not re-run the check, so the older lines are unchanged. If €0.0948 is right, the on-demand fallback lines are about 12% low, roughly €15 per month for two nodes.

**vCPU quota.** Source: `az vm list-usage -l swedencentral`, run by the engineer on 2026-12-27 (free trial subscription).

| Quota | Limit | In use |
| --- | --- | --- |
| Total Regional vCPUs | 4 | 0 |
| Total Regional Low-priority vCPUs | 3 | 0 |
| `standardDASv5Family` (D2as v5) | 4 | 0 |

Spot nodes count against the Total Regional Low-priority quota, not against the Total Regional or the family quota. Two quotas matter:

- **Low-priority (spot), default sessions:** two spot nodes need 4 vCPUs, one upgrade node adds 2, and 2 stay spare, so 8. The current limit is 3, which is too low.
- **Total Regional and D2as v5 family:** the peak matters for sessions with `PLATFORM_SPOT=false`, when all five nodes are on demand: 5 nodes at 2 vCPUs is 10, plus 2 for the extra node during an AKS upgrade, so 12. The current limit is 4, which is too low. In a default spot session only the 3 system nodes are on demand (6 vCPUs, 8 during an upgrade).

**Quota request.** Request 24 Total Regional vCPUs and 24 for the D2as v5 family in Sweden Central (twice the on-demand peak of 12, so an autoscaler or a second upgrade does not fail an apply), and 8 Total Regional Low-priority vCPUs for the spot nodes. A free trial subscription cannot raise quota, so the request waits for the upgrade to pay-as-you-go (see [ADR 0018](../adr/0018-budget-control-after-free-trial.md)). Raise it from the portal under Subscriptions, Usage + quotas, before the phase 3 apply, and re-run `az vm list-usage -l swedencentral` after the upgrade, because the defaults may differ. Status: not yet raised.

**PostgreSQL vCPU quota.** Source: the engineer's quota check in `swedencentral` on 2026-12-31 ([ADR 0021](../adr/0021-prod-postgresql-general-purpose.md)).

| Quota | Limit | In use |
| --- | --- | --- |
| `cores` | 24 | 0 |
| `standardDDSv5Family` | 4 | 0 |
| `standardBSFamily` | 8 | 0 |

The prod primary and its standby use all 4 `standardDDSv5Family` vCPUs. A point-in-time restore creates a second server of the same size, so the restore test needs at least 6. Request 8 for `standardDDSv5Family` before phase 5. Dev Burstable fits the `standardBSFamily` limit of 8. Status: not yet raised.

## Cost per hour and per session (Base Edition)

Base Edition rates. Per hour and per session figures are for a session with hub, dev and prod all deployed, one month of 730 hours divided by the calculator's monthly price.

| Item | Per hour |
| --- | --- |
| Outbound internet: a NAT Gateway in each VNet (hub, dev, prod), 100 GB processed a month | €0.13 |
| Bastion Standard, only in sessions started with `PLATFORM_BASTION=true` | €0 (€0.26 when on) |
| Edge: Application Gateway for Containers in dev and prod | €0.36 |
| Kubernetes: three system nodes, two spot nodes, five P10 OS disks | €0.45 |
| PostgreSQL, dev: Burstable B1ms, 32 GB | €0.02 |
| PostgreSQL, prod: General Purpose D2ds v5 with zone-redundant HA, 32 GB each for primary and standby ([ADR 0021](../adr/0021-prod-postgresql-general-purpose.md)) | €0.35 |
| Redis | in-cluster, €0 |
| Private endpoints (8), private DNS zones (12) | €0.08 |
| Log Analytics at 1 GB a day | €0.09 |
| Azure Backup for AKS, prod, 3 namespaces | €0.04 |
| Defender for Containers, only in phase 6 sessions that demonstrate it | €0 (€0.08 when on) |
| ACR Premium, Blob storage, Key Vault | €0.07 |
| **Per hour** | **€1.60** (€1.94 with Bastion and Defender on) |
| **Per session (10 hours)** | **€16** (€19 with both on) |
| Session with hub and dev only, no prod (phases 3–4) | €0.79 per hour, about €8 |
| One day left running (24 hours) | €38 (€47 with both on) |
| One month left running by mistake | €1,170 (€1,420 with both on) |

Log Analytics is billed per GB, not per hour, and the first 5 GB a month are free, so the hourly figure is conservative for on-demand use. ACR is billed per day. Backup for AKS only exists once prod does.

The last rows are why the platform has budget alerts, a `down` workflow that fails when resources are left, an evening leftover-resources check (see [Deployment Control](06-deployment-control.md)), and an **Azure-side leftover alert** that works even when GitHub Actions does not run:

- An Azure Monitor **log-based alert rule** in `_global/monitoring` queries the Activity Log / ARM every 4 hours for any resource outside the persistent allow-list (`rg-shared-tfstate`, `rg-global-*`, `rg-ci-test`) that has existed for more than 2 hours, and fires on any match. Routes to the same Teams webhook as the security alerts (no SMS; the alert is informational, not urgent). Cost: one log alert rule, about €1.50/month at West Europe list prices (26 November 2026). Alert rules are billed per rule per month, not per fire.
- A **subscription budget alert** at 50/80/100% of €450 adds a second rail. Budget alerts are free.

Both alerts are notify-only; neither stops spending. The point of the Azure-side rule is that if GitHub Actions is down, the engineer is on holiday, or the workflow is disabled, Azure itself still raises the flag.

### Base Edition running 24/7, line by line

Each line was entered in the Azure Pricing Calculator, except where noted.

| Line | Per month | What was entered |
| --- | --- | --- |
| AKS: 3 system nodes, D2as v5 | €204.46 | 3 clusters, Standard tier with the "No SLA" option, so no management fee |
| AKS: 5 OS disks, Premium SSD P10 | €97.31 | 3 system and 2 spot nodes |
| AKS: 2 spot nodes, D2as v5 | €27.74 | €0.0190 per hour each, from the Retail Prices API |
| AKS: 2 on-demand nodes, D2as v5 (fallback when `PLATFORM_SPOT=false`) | €123.80 | €0.0848 per hour each, from the Azure Pricing Calculator; delta over spot is +€95.84/month or +€0.13/hour, see [Deployment Control](06-deployment-control.md) — Spot capacity |
| NAT Gateway ×3 | €92.51 | €29.49 each, plus 100 GB processed (€4.04); the calculator caps one row at 744 hours, so one gateway was priced and multiplied |
| Application Gateway for Containers ×2 | €263.97 | 2 gateways, 2 frontends, 2 associations (€204.46 of the total) and 2 capacity units |
| PostgreSQL, dev | €17.21 | Burstable B1ms, €0.0181 per hour, 32 GB at €0.1248 per GB per month (Retail Prices API, 2026-12-31) |
| PostgreSQL, prod | €256.92 | General Purpose D2ds v5 with zone-redundant HA: 4 vCores at €0.0852, 32 GB each for primary and standby (the standby storage price is an assumption), geo-redundant backup free under 16 GB local backups, see [ADR 0021](../adr/0021-prod-postgresql-general-purpose.md) |
| ACR Premium | €44.88 | One registry; geo-replication is on by default in the calculator and was switched off |
| Private endpoints ×8 | €54.22 | Includes the default 100 GB in and out |
| Log Analytics | €67.10 | 1 GB a day of analytics logs |
| Azure Backup for AKS | €32.32 | €10.77 per namespace, 3 namespaces in prod |
| Private DNS | €5.75 | 12 zones, 1 million queries |
| Blob storage, LRS | €2.77 | 100 GB |
| Key Vault, Container Apps runner | about €0 | Calculator defaults; the runner stays inside the free grant |
| **Subtotal** | **€1,167.16** | €1.60 per hour |
| Defender for Containers | €61.67 | 10 vCores at €0.0084 per vCore-hour |
| Bastion Standard | €190.04 | €0.26 per hour |
| **Total, both always on** | **€1,418.87** | €1.94 per hour |

The largest lines are the two Application Gateway for Containers instances (the association alone is €0.14 an hour each), Bastion and the OS disks. Switching OS disks to Standard SSD would lower the disk line; it was not priced. Outbound internet traffic and Key Vault operations are not included; both are small for a live session.

**Identity license:** PIM and Conditional Access need Microsoft Entra ID P2, about $9 per user per month (US list price, annual commitment). PIM approval needs a second admin identity, so keeping PIM after the free trial means two licenses, about $18 a month. The plan is the free P2 trial during phase 2, then either the licenses or the free fallback described in [Security](11-security.md). It is billed outside Azure and not included in the figures here.

**Persistent layer between sessions:** about €3–8 per month for the state storage account (100 GB of Blob costs €2.77), the cost export storage and the capped Log Analytics workspace, which ingests little when no session runs. Activity Log data in Log Analytics is free. The three Key Vaults ([ADR 0003](../adr/0003-persistent-key-vault.md)) bill per operation, not per hour; idle between sessions they add close to €0. `ghcr.io/<owner>/<repo>` holds the canonical signed-and-attested images between sessions ([ADR 0006](../adr/0006-acr-session-scoped-ghcr-upstream.md)); storage and bandwidth are free for a public repository.

## Scenarios

| Scenario | Approx. cost |
| --- | --- |
| Build, phases 1–2 (Foundation, Governance): only the persistent layer | €0–10 |
| Build, phases 3–4: about 8 sessions with hub and dev, 7–10 hours each, at €0.79 per hour | €44–63 |
| Recording: one session with Bastion on | €19 |
| Persistent layer for about 3 months | €10–25 |
| **Build and recording total** | **€73–117** |
| Live sessions: 10 to 20 live sessions, each 3–4 hours of platform walkthrough plus about 2 hours to apply and destroy (5–6 billed hours at €1.60–1.94) | €80–233 |
| Restore test sessions: 4 to 6 runs, one every month during the build and two during live sessions (about €3.50–4.50 per run, see [Storage, Backup and DR](13-storage-backup-dr.md) — The restore test session) | €14–27 |
| Recorded walkthrough: one recorded 10-hour session that stands up prod, runs one dev→prod digest promotion, tears down (see [ADR 0010](../adr/0010-delivery-scope.md), Option A) | €19 |
| Persistent layer for about 2 more months | €6–16 |
| **Total** | **€192–412** |

There is no build row for phases 5 and 6: [ADR 0010](../adr/0010-delivery-scope.md) ends the live build after phase 4, and the promotion walkthrough and the restore tests have their own rows above.

Assumptions: each build session in phases 3–4 bills 7 to 10 hours; there are 4 to 6 restore test runs, each 2 to 2.5 billed hours at €1.78 per hour (€1.60 plus about €0.18 for the second PostgreSQL server); the top of the live-session range has Bastion and Defender on every time, and the bottom has them off.

The subscription budget alerts at 50%, 80% and 100% of €450. At the top of the range the total is €412, which leaves €88 under the hard limit of €500. That margin covers one rehearsal of the promotion walkthrough, about €19, before it is recorded. The plan keeps Bastion and Defender off unless a live session needs them, demonstrates dev only when prod is not the point (about €4–5 per live session for hub and dev, instead of about €8–12 with prod), and destroys straight after. No Enterprise Edition component is ever created (the budget guard policy denies them), so no single 10-hour session costs more than about €19.

| Over about 3 months | Approx. cost |
| --- | --- |
| All Enterprise Edition components, 24/7 (add-on costs below) | €15,780–22,500 |
| Base Edition build, 24/7 | €3,500–4,260 |
| **Base Edition build on demand, as above** | **€192–412** |

**Pay-As-You-Go from the start** (see [ADR 0016](../adr/0016-sandbox-region-sweden-central.md) for the sandbox region). Pay-As-You-Go has no spending limit, so the €500 cap (CON-03) rests on the budget alert at €450 and the policy guard on named expensive SKUs, not on Azure stopping spend (see [Security](11-security.md)).

## Not priced, watch for

These items are not in the hourly figure because they do not meter on the clock:

| Item | Why it is not in the per-hour figure | What to watch |
| --- | --- | --- |
| GitHub Actions minutes | The repository is public, so GitHub-hosted runners are **unlimited free**; the hub runner on Container Apps bills per job-second against the cost line above | If the repository ever goes private, the free tier is 2,000 minutes/month and the `release-images` plus session apply/destroy workflows would exceed it. Check the "Billing & Plans" page before any visibility change. Add a step in `ci.yml` asserting `github.repository_visibility == 'public'` and failing the workflow if the assumption breaks: this makes a silent billing change impossible (NFR-10, CON-03) |
| Log Analytics ingestion past the daily cap | The cap (1 GB/day) truncates ingestion once hit; the hourly figure assumes the cap holds | A session that bursts policy-eval or Defender findings hits the cap and emits an Azure Monitor alert (already in `_global/monitoring`); raising the cap raises the bill. Review before raising |
| Partial-hour billing on a failed destroy | `down.sh` fails loudly if any resource is left; the hourly figure assumes clean teardown | A destroy that stops at a delete lock keeps the per-hour meter running on NAT, AGC, OS disks and Backup vault until the next session resolves it. The Azure-side leftover alert (below) covers the case where the engineer does not notice |
| Docker Hub rate limits | [ADR 0006](../adr/0006-acr-session-scoped-ghcr-upstream.md) moved the per-session image pull to `ghcr.io`, which has no anonymous-pull limit | If a workload bypasses `gitops/images.lock` and pulls directly from Docker Hub, a NAT Gateway's shared egress IP can rate-limit the next session's imports. Kyverno's "images from ACR only" policy already rejects such pods; this is the belt to that braces |
| NAT Gateway data processing | The hourly €0.13 line covers three gateways' fixed hourly charge plus 100 GB/month processed; the first 100 GB is included, so Base Edition pays only the fixed | A session that uploads many GB (seed data refresh, cluster image rebuilds via Docker Hub, prolonged egress) can exceed the 100 GB allowance on one gateway; €0.045 per additional GB. Verify the monthly total after any session that pushes data egress above ordinary |

None of these is priced into the €1.60/hour figure. They sit here so a reviewer sees the shape of the bill, not only the hourly line.

## FinOps practice

The project shows the FinOps loop on a small scale: make cost visible, attribute it, act on it.

| Practice | How |
| --- | --- |
| Visibility before spending | Infracost CLI in every pull request. The CLI needs an `INFRACOST_API_KEY`: the free Infracost Cloud tier covers the Base Edition cadence (100 cost runs per month at the time of writing, 2026-12-03 — verify before relying on it). The key is stored as a GitHub Actions secret, scoped to the `infracost` workflow, and is **not** committed. Running cost: €0. This page is updated whenever a change moves cost by more than ~20% |
| Attribution | `env`, `edition`, `owner`, `cost-center` tags enforced by policy and inherited by the resources AKS creates in its node resource groups; a budget per environment resource group |
| Kubernetes cost allocation | OpenCost in every cluster (free, in-cluster), so cost splits by namespace and workload; the AKS cost analysis add-on is the Azure-native alternative on Standard-tier clusters |
| Cost per session | The evening leftover-resources workflow also queries Cost Management with the `mi-ci-leftover` identity (Cost Management Reader + Reader at platform resource-group scope, never at subscription scope — see [Security](11-security.md)) for the previous session and appends the result to `docs/cost/sessions.md`, so the real cost of the build is measured, not estimated |
| Dashboards | A Grafana dashboard from OpenCost per environment and namespace (OpenCost emits Prometheus metrics; Grafana scrapes Prometheus, not Azure Monitor directly — see [Observability](12-observability.md)); Azure Cost Analysis views saved per `env` tag **in the Azure portal** (Cost Management, not Grafana); daily cost exports to persistent Blob Storage |
| Right-sizing | VPA in recommendation mode and Azure Advisor recommendations reviewed in the weekly operations check; node sizes changed through `env.hcl.settings` |
| Scope as a cost decision | Every Enterprise Edition component is priced below with the need that would justify it, so leaving it out is a recorded trade-off, not an omission |
| Commitments | Reservations and savings plans only for resources that run all year: none in Base Edition; in an Enterprise Edition deployment they cut about 25–30% |

## Per-Enterprise-Edition-component add-on costs

Each Enterprise Edition component is added only when a customer requirement calls for it. The rows below are the add-on cost per component, 24/7, in addition to the Base Edition cost. See the budget guard named deny list in [Deployment Control](06-deployment-control.md) for the components subject to the subscription-level deny policy.

| Enterprise Edition component | Add-on cost per month (24/7) | Notes |
| --- | --- | --- |
| Azure Firewall Standard | €900–1,000 | $1.25/hour (Standard); Basic is ~€290/month with lower throughput; Premium is ~€1,260/month. Retail Prices API, November 2026. The largest single add-on. |
| Front Door Premium + WAF | €350–550 plus traffic | Front Door Premium base + WAF policy; traffic add-on depends on volume |
| VPN Gateway (active-active, VpnGw1) | €280–320 | Active-active doubles the gateway cost; from memory, not re-priced |
| DNS Private Resolver (two endpoints) | €330–370 | From memory, not confirmed |
| DDoS Network Protection | €2,700+ | Fixed monthly fee regardless of traffic; priced per VNet protected |
| Azure Managed Redis (Balanced B10, non-clustered — Celery minimum) | €215–430 | Balanced B10 ~€215/month, B20 ~€430/month. Retail Prices API, November 2026 |
| Azure Managed Grafana (Standard tier) | €100–150 | Hourly charge plus a charge per active user |
| Microsoft Sentinel | €150–600+ | Charged per GB of Log Analytics data ingested; grows with log volume |
| Microsoft Fabric F2 + Purview Unified Catalog | €340–410 | West Europe prices; Power BI Pro licenses extra, outside Azure |
| Regional DR (second hub + second prod, ACR geo-replication) | €1,500–2,500 | Roughly double the hub and prod cost for the second region, minus savings on a scaled-down DR standby |
| On-premises copy (VPN Gateway + DNS Private Resolver already counted) | €0–50 | Data transfer over VPN; `pg_dump` egress; small at typical database sizes |
| QA environment | €400–600 | Same shape as dev; on-demand nodes and Standard-tier AKS in QA adds cost |
| Data platform (Fabric F2 + Purview) | €340–410 | Same as the Fabric row above |
| Automated remediation | Not costed | Depends on model calls and incident frequency; see [Automated Remediation](16-automated-remediation.md) |

With one-year reservations on compute-heavy components: about 25–30% off the AKS and PostgreSQL lines. Reservations only suit resources that run all year.

**Notes:** Azure Managed Redis replaces Azure Cache for Redis, which has blocked new instances since 1 October 2026 and retires on 30 September 2028. The Managed Redis line uses Balanced B10 as the floor: Celery (Saleor's task queue) does not support Redis Cluster, so the instance must use the non-clustered policy, which is only available on the Balanced and Memory Optimized tiers (see [Workload Contract](10-workload-contract.md) — Data services).

**Price check:** every Base Edition line in the 24/7 table above was priced in the Azure Pricing Calculator on 26 November 2026 (spot from the Retail Prices API). Enterprise Edition component rows were priced at the same date where noted; rows marked "from memory" or "not re-priced" should be verified before quoting to a customer. The measured cost per session in `docs/cost/sessions.md` replaces the Base Edition estimates as soon as it exists.

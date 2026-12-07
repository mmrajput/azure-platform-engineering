# Observability

Azure-native monitoring for Azure resources, the self-hosted open-source stack for Kubernetes. The design is built in two stages:

| Stage | Azure resources | Kubernetes | Where people look |
| --- | --- | --- | --- |
| **Base Edition: planned in phases 3–6** | Azure Monitor metrics, a persistent Log Analytics workspace, Azure Monitor alerts | Prometheus, Loki, Tempo, Alertmanager and **Grafana on the management cluster** in the hub | Grafana for Kubernetes and workloads; the Azure portal (Azure Monitor) for Azure resources |
| **Enterprise Edition component (Azure Managed Grafana): documented, built per customer requirement** | Unchanged | Unchanged, plus a Private Link Service in front of the stores | **Azure Managed Grafana in the hub resource group, outside the hub VNet and the management cluster**, showing both sides in one place |

The stores, collectors and alert rules are identical in both stages. The migration replaces only the place people look, so it is a contained change rather than a redesign. Everything built now is chosen so that the move costs as little as possible (see Migration path).

## Which signal goes where

| Signal | Collected by | Stored in | Why this side |
| --- | --- | --- | --- |
| PaaS metrics: PostgreSQL CPU and connections, Application Gateway for Containers requests (Enterprise Edition components add: Azure Managed Redis, Front Door Premium, Azure Firewall) | Azure itself | Azure Monitor metrics | Free and automatic; rebuilding them with exporters would be worse and cost effort |
| PaaS resource logs: Key Vault audit, PostgreSQL logs (Enterprise Edition components add: Firewall and WAF logs) | Diagnostic settings | Log Analytics; audit logs also archived to Storage | Only Azure can emit them. Cheaper log plans and a daily cap keep cost low; the Analytics plan only for logs that alerts query |
| AKS control plane logs: API server, audit | Diagnostic settings | Log Analytics (API server); Storage (audit) | The control plane is managed: there is no other way to get them |
| Activity Log, Entra sign-in and audit logs, Service Health, Resource Health | Azure | Log Analytics and Azure Monitor | Free or cheap, and the only source for "Azure itself has a problem" and for security alerts |
| VNet flow logs with Traffic Analytics | Network Watcher | Monitoring storage and Log Analytics | Enterprise Edition component; shows which flows the firewall and NSGs allowed |
| Kubernetes and workload metrics, logs, traces | Grafana Alloy agent in every cluster | Prometheus, Loki and Tempo on the management cluster; long-term data in Blob Storage | Portable, no per-sample charges, PromQL and LogQL. Spokes send over the hub peering |

**Not used:** Azure Monitor managed service for Prometheus and Container Insights. They would duplicate the open-source stack and charge per sample or per GB for data that is already collected.

**Log plans:** the Basic plan suits high-volume resource logs that are searched rarely. The Auxiliary plan, first limited to custom tables, now also supports a subset of standard Azure tables; check which resource-log tables qualify on the day of the build.

**The workspace is persistent.** It lives in `_global/monitoring` (see [Infrastructure as Code](05-iac-terragrunt.md)), so every diagnostic setting has a fixed target, security alerts keep working between sessions, and no soft-deleted workspace name blocks the next build. Every Azure resource module creates a diagnostic setting pointing at it, with the workspace ID from a `dependency` on `_global/monitoring`. The tenant-root policy "audit missing diagnostic settings" (see [Governance](04-governance-enterprise-layer.md)) catches any resource that was created without one. The daily cap (1 GB to start) keeps a noisy session from spending the budget.

**What survives teardown for the self-hosted stores.** Prometheus, Loki and Tempo run inside the management cluster, which is destroyed every evening. The split is explicit so a stale query does not silently return partial data in the next session:

| Store | What is in Blob (persists) | What is lost on teardown | Behaviour on first query of a new session |
| --- | --- | --- | --- |
| Prometheus (kube-prometheus-stack) | Nothing — Prometheus is not configured for remote-write in Base Edition | Metrics older than the current session | Fresh series only |
| Loki | Chunks and the boltdb-shipper index are both uploaded to `st-obs-<region>/loki/` (schema v13); per-ingester WAL is lost | WAL entries not yet flushed at destroy; compactor state | Historical logs query correctly after the ingester finishes its first periodic index-shipper sync (~15 min) |
| Tempo | Blocks are uploaded to `st-obs-<region>/tempo/`; WAL is lost | Traces from the last ~10 s of the previous session (unflushed WAL) | Historical traces queryable immediately; TraceID lookups work across sessions |

In short: **metrics are session-scoped; logs and traces persist across sessions through Blob, with a known-small loss window at teardown.** Blob versioning is on so a corrupt object can be reverted without losing the rest of the history (see [Storage, Backup and DR](13-storage-backup-dr.md)).

## Now: Azure Monitor plus self-hosted Grafana

```mermaid
flowchart LR
    subgraph SRC[Sources]
        direction TB
        AZR[Azure resources<br/>PostgreSQL, Key Vault,<br/>App Gateway for Containers]
        AKS[AKS clusters<br/>mgmt, dev, prod<br/>Alloy agent in each]
    end

    subgraph AZM[Azure-native]
        direction TB
        MET[Azure Monitor metrics<br/>automatic, free]
        LAW[Log Analytics<br/>persistent, capped]
        AZA[Azure Monitor alerts]
    end

    subgraph OSS[Open source, mgmt cluster in the hub]
        direction TB
        STORES[Prometheus · Loki · Tempo<br/>long-term data in Blob]
        AM[Alertmanager]
        GRAF[Grafana]
    end

    PORTAL([Azure portal])
    RCV([Teams · Azure DevOps ticket ·<br/>webhook])

    AZR --> MET
    AZR --> LAW
    AKS -->|control plane logs| LAW
    AKS -->|metrics, logs, traces| STORES
    MET --> AZA
    LAW --> AZA
    STORES --> GRAF
    STORES --> AM
    MET --> PORTAL
    LAW --> PORTAL
    AZA --> RCV
    AM --> RCV

    classDef az fill:#e6f1fb,stroke:#185fa5
    classDef oss fill:#e1f5ee,stroke:#0f6e56
    class AZR,MET,LAW,AZA az
    class AKS,STORES,AM,GRAF oss
```

- **Grafana** runs on the management cluster, deployed by ArgoCD with the kube-prometheus-stack chart (`gitops/addons/observability/`). Sign-in uses Grafana's native Entra ID (`azuread`) provider, with the same Entra groups that later map to Managed Grafana roles. Dashboards come from Git through the chart's dashboard sidecar.
  - **Grafana `root_url` is `http://localhost:3000/`** and `server.serve_from_sub_path = false`, because engineers reach Grafana over `kubectl port-forward svc/grafana 3000:80` (no ingress; see Access below). With that, the OAuth callback that Grafana constructs is `http://localhost:3000/login/azuread`.
  - **The Entra application registration for Grafana lists exactly one redirect URI: `http://localhost:3000/login/azuread`**, registered as a "Web" platform (the platform that permits `localhost` as a reply URL; Entra only allows `http://` on `localhost`, every other host must be `https://`). The Grafana OIDC client secret is `grafana-oidc-client-secret` in Key Vault, flagged `external: true` in `secrets.yaml` per [ADR 0003](../adr/0003-persistent-key-vault.md) — the engineer sets it once per vault when the app is first registered.
  - **Bastion-tunnel sessions use the same URI.** `az aks bastion` opens a local TCP tunnel to the management cluster API; `kubectl port-forward` on top still binds `localhost:3000`, so the browser still sees `http://localhost:3000` and Entra accepts the same redirect. No separate Entra app per access path.
  - The Entra app's client ID, tenant ID and group-claim settings are set in the Helm values and referenced in the chart's `grafana.ini` block; the client secret is mounted from Key Vault by the Secrets Store CSI driver.
- **Azure resources** are watched in the Azure portal: Azure Monitor metrics charts, Log Analytics queries (KQL) and Azure Monitor alerts. Grafana has no Azure Monitor data source in this stage, which keeps it free of Azure credentials.
- **Access:** Grafana and ArgoCD have no ingress at all. In a session that needs a UI (started with `PLATFORM_BASTION=true`), engineers open Azure Bastion's native tunnel to the management cluster API with `az aks bastion` and use `kubectl port-forward`. Otherwise `az aks command invoke` is enough. The decision and its alternatives (a point-to-site VPN, a public ingress limited to one IP address) are recorded in the phase 3 access ADR.

### Alerting now

Two engines, each alerting on what it sees best, both sending to the same receivers.

| Engine | Alerts on | Defined in |
| --- | --- | --- |
| Alertmanager | Pods, nodes, workload errors and latency, SLO burn rates, clusters that stop reporting | PrometheusRule objects in `gitops/`; SLO burn-rate rules are generated from `docs/slo/<service>.yaml` by Sloth at CI time ([ADR 0009](../adr/0009-slo-tool-sloth-and-saleor-instrumentation.md)) |
| Azure Monitor alerts | PostgreSQL and gateway metrics; Service Health; Resource Health; failed or missing backups; **management cluster node and pod readiness** | `hub/04-observability` (Terraform) |
| Azure Monitor alerts, persistent | Log Analytics daily cap reached; security alerts (role assignments outside CI, break-glass sign-in, Conditional Access changes) | `_global/monitoring` (Terraform) |

Grafana itself defines no alert rules. Alert rules live in the engines that evaluate them, so moving Grafana later moves no alerts.

The readiness alert watches the watcher. In this stage Prometheus, Alertmanager and Grafana all run on the management cluster, so a problem there would also silence the alerts about it. The AKS platform metrics for node and pod readiness are free and evaluated by Azure, outside the cluster, so they still fire when the cluster cannot.

## Enterprise Edition component: Azure Managed Grafana, owned by the hub

```mermaid
flowchart LR
    USERS([Engineers<br/>Entra ID · MFA · roles])
    MET[Azure Monitor metrics<br/>platform service]

    subgraph RG[Hub resource group: owned, billed, governed by the hub]
        direction LR
        subgraph VNET[Hub VNet]
            direction TB
            MGMT[Management cluster<br/>Prometheus · Loki · Tempo ·<br/>Alertmanager · ArgoCD]
            PLS[Private Link Service<br/>internal load balancer]
            MGMT --> PLS
        end
        AMG[Azure Managed Grafana<br/>PaaS, outside the VNet,<br/>Microsoft-managed network]
    end
    LAW[Log Analytics<br/>persistent global resource group]

    USERS --> AMG
    AMG -->|managed private endpoint| PLS
    AMG -->|managed identity| LAW
    AMG -->|managed identity| MET

    classDef az fill:#e6f1fb,stroke:#185fa5
    classDef oss fill:#e1f5ee,stroke:#0f6e56
    classDef graf fill:#efedff,stroke:#7c3aed
    class PLS,LAW,MET az
    class MGMT oss
    class AMG graf
```

"In the hub" means two different things, and Managed Grafana is in only one of them:

| Boundary | Managed Grafana | Why |
| --- | --- | --- |
| Hub resource group (hub subscription in an enterprise) | **Inside** | It serves every environment, so the hub owns it: billing, tags, policy and role assignments sit with the hub, like Key Vault and ACR |
| Hub VNet | **Outside** | It is a PaaS service that runs in a Microsoft-managed network. It reaches into the hub only through the managed private endpoint; engineers can reach it through a private endpoint that does sit in the hub VNet |
| Management cluster | **Outside** | The point of the move: it keeps working when the cluster it watches does not |

Log Analytics already sits outside every VNet, in the persistent global resource group.

- **Independence.** When the management cluster fails, Managed Grafana still shows every Azure metric and log, and its one alert rule reports that Prometheus or Loki stopped answering.
- **One place for both sides.** Checkout latency from Prometheus next to PostgreSQL CPU and connections from Azure Monitor, filtered by the same environment variable, answers "is it the app or the database?" in one view.
- **No secrets.** Managed Grafana reads Azure Monitor and Log Analytics with its managed identity (Monitoring Reader and Log Analytics Reader), and reaches the self-hosted stores through a managed private endpoint to a Private Link Service. AKS creates that Private Link Service from an annotation on a Kubernetes Service, which ArgoCD deploys, so it stays in GitOps.
- **Less to run.** Entra ID sign-in, roles, upgrades and a 99.9% SLA come with the service.
- **Tier.** Standard. The Essential tier can no longer be created for new workspaces and has no private networking.

### Options considered

| Option | For | Against | Verdict |
| --- | --- | --- | --- |
| Azure Managed Grafana (Standard), in the hub resource group | Outside the management cluster; Entra ID and Azure roles built in; managed identity for Azure data; managed upgrades; SLA | Hourly charge plus a charge per active user; one more resource per session | **Enterprise Edition component; built when a customer needs it** |
| Self-hosted Grafana on the management cluster | No extra charge; dashboards from Git via the Helm chart; already part of the open-source stack | Blind exactly when the management cluster fails; Entra sign-in, upgrades and backups are ours to run | **Now**, with a readiness alert outside the cluster to cover its weakness |
| Grafana Cloud | Free tier, fully managed | Telemetry leaves the Azure tenant, a hard case for German regulated customers (DSGVO) | Rejected |
| Azure Monitor dashboards with Grafana (in the portal) | No extra charge | Limited to Azure data sources at the time of writing, so it cannot show Loki or Tempo | Rejected; recheck when migrating |

### Alerting in the target stage

```mermaid
flowchart LR
    AM[Alertmanager<br/>pods, nodes, SLO burn rates]
    AZA[Azure Monitor alerts<br/>PaaS metrics, Service and<br/>Resource Health, security]
    GA[Managed Grafana alert<br/>only: Prometheus or Loki silent]
    RCV([Same receivers<br/>Teams · Azure DevOps ticket ·<br/>webhook])

    AM --> RCV
    AZA --> RCV
    GA --> RCV

    classDef az fill:#e6f1fb,stroke:#185fa5
    classDef oss fill:#e1f5ee,stroke:#0f6e56
    classDef graf fill:#efedff,stroke:#7c3aed
    class AZA az
    class AM oss
    class GA graf
```

Managed Grafana gets exactly one alert rule: its data sources stopped answering. Everything else stays where it is. Using Grafana for all alerts would make the dashboard tool part of every alert path.

## What happens when something fails

| What fails | Now | Target |
| --- | --- | --- |
| Management cluster | Kubernetes dashboards and Alertmanager are down. Azure Monitor alerts still fire, including the readiness alert for the management cluster itself, and Azure resources stay visible in the portal | As now, and Managed Grafana still shows every Azure signal and alerts that Prometheus went silent |
| Grafana | Dashboards lost until ArgoCD restarts it; all alerting continues | Dashboards lost until Microsoft restores the service; all alerting continues |
| A spoke cluster | Its Alloy agent stops sending; a Prometheus rule fires when an expected cluster stops reporting | Same |
| Log Analytics daily cap reached | Collection stops until the next day; an Azure Monitor alert on the cap says so, so the gap is not silent | Same |
| Azure in the region | Service Health alerts say it is not our fault, the first question in any incident | Same |

## Migration path

### Choices now that keep the migration small

- **Dashboards are JSON in Git** (`gitops/addons/observability/dashboards/`), never edited only in the UI. Data sources have fixed UIDs (`prometheus`, `loki`, `tempo`), so the same JSON works in both Grafanas.
- **No alert rules in Grafana.** Alerts live in PrometheusRule objects and Azure Monitor, so moving Grafana moves no alerts.
- **Entra ID sign-in from the start,** with the same groups (`grp-grafana-viewers`, `grp-grafana-editors`, `grp-grafana-admins`) that later map to the Managed Grafana roles.
- **Prometheus, Loki and Tempo are reached through stable internal Service names,** so adding the Private Link Service later is one annotation on a Service, not a redesign.

### Steps

1. **Add Managed Grafana** to `hub/04-observability`: the workspace (Standard tier), its managed identity with Monitoring Reader on the subscription and Log Analytics Reader on the workspace, and the Entra group role assignments.
2. **Expose the stores privately.** ArgoCD deploys internal LoadBalancer Services for Prometheus, Loki and Tempo with the AKS Private Link Service annotation.
3. **Connect.** Terraform creates the managed private endpoint from Managed Grafana to the Private Link Service, and the connection is approved, which takes two approvals.
4. **Provision dashboards and data sources** with the Grafana Terraform provider from the same JSON in Git. Grafana's API is private, so this job runs on the hub runner.
5. **Run both side by side** for at least one game-day, to compare dashboards and confirm the "Prometheus silent" alert fires when Prometheus is scaled to zero.
6. **Retire the self-hosted Grafana:** remove it from the observability values in `gitops/`, and keep the management cluster readiness alert in Azure Monitor.

Each step is one PR and can be reverted on its own. Steps 1 to 4 add things without touching the running setup.

## Cost

| Item | Now | Target, additionally |
| --- | --- | --- |
| Azure Monitor platform metrics, Activity Log, Service Health | Free | — |
| Log Analytics ingestion | Cheaper plans for high-volume logs, Analytics plan only where alerts query; one daily cap on the persistent workspace | — |
| Azure Monitor alert rules | A small monthly charge per metric and log alert rule; activity log, Service Health and Resource Health alerts are free | — |
| VNet flow logs and Traffic Analytics | — | Enterprise Edition component: storage plus Traffic Analytics processing per GB |
| Grafana | €0 extra; runs on the management cluster's nodes | Managed Grafana Standard: hourly instance charge plus a monthly charge per active user. Destroyed with each session like everything else |
| Private Link Service, managed private endpoint | — | Small hourly charge per endpoint plus per-GB processing |

Exact prices are not confirmed here. Check Log Analytics ingestion per plan, alert rule prices and Managed Grafana Standard in the Azure pricing calculator for the chosen region before updating [Cost Estimate](14-cost-estimate.md).

## Rules

- Azure resources are monitored by Azure Monitor and Log Analytics; Kubernetes and workloads by the self-hosted stack. Managed Prometheus and Container Insights are never added.
- Every Azure resource module creates a diagnostic setting to the persistent Log Analytics workspace.
- The workspace has a daily cap, and an alert when it is reached.
- Alert rules live in Alertmanager (PrometheusRule) and Azure Monitor, never in Grafana; the only future exception is the Managed Grafana rule that watches its own data sources.
- Dashboards are JSON in Git with fixed data source UIDs; changes made in the UI are exported back to Git or lost.
- Until the migration, an Azure Monitor alert on management cluster readiness covers the fact that Grafana, Prometheus and Alertmanager share one cluster.

**Interview answer:** "Why both Azure Monitor and Prometheus?" Each covers what it sees best. Azure already measures every PaaS resource for free and is the only source of its resource logs and health events, so rebuilding that with exporters adds cost and loses data. Inside Kubernetes the open-source stack is portable, cheaper at volume and what most teams already know. Today Grafana runs on the management cluster, with an Azure Monitor alert on that cluster's readiness because a monitoring stack cannot report its own outage. The Log Analytics workspace is the one piece that never gets torn down, so security alerts work even between sessions. The target is Azure Managed Grafana, owned by the hub resource group but running outside the hub VNet and the cluster it watches, reading Azure data with a managed identity and the self-hosted stores over a private endpoint. Dashboards and alerts were kept out of Grafana's own storage from the start, so that move is a handful of small PRs.

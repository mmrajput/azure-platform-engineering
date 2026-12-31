# Azure Reference Architecture

*Owner: Mahmood Rajput · Status: planned · ADRs: [0001](../adr/0001-base-and-enterprise-editions.md) · Requirements: FR-06, NFR-04*

The cloud-agnostic design mapped to Azure, following the landing zone pattern: one subscription per environment in an enterprise, spoke VNets peered to a hub VNet, all PaaS services behind private endpoints. This project runs every environment in a single subscription; see [Subscription Model](02-subscription-model.md).

## Base Edition and Enterprise Edition

Every component carries one of two edition labels:

- **Base Edition** (`edition = base`): the components this project builds and deploys end to end. Together they form a small but faithful slice of the full design — governance, a private hub and spoke, GitOps, a running workload, observability, supply-chain security and tested backups — at a size that fits a sandbox subscription with a €500 budget. Base Edition is not a throwaway prototype; it proves the architecture, the workflows and the repository structure on a real subscription. See [ADR 0001 — Base Edition and Enterprise Edition](../adr/0001-base-and-enterprise-editions.md).
- **Enterprise Edition** (`edition = enterprise`): additional stacks added to an environment when a customer requirement calls for them. No Enterprise Edition modules or stacks exist in this repository; the proof of "no redesign" lives in seam tests inside every Base Edition module. The per-component playbook is in [Enterprise Components](enterprise-components.md).

Upgrades inside Base Edition (zones, SKU, HA mode, storage redundancy, retention) are settings in each environment's `env.hcl`, not separate components. Dev and prod can carry different settings. The guards are listed in [Deployment Control](06-deployment-control.md) and the budget guard policy is defined in [Governance](04-governance-enterprise-layer.md).

```mermaid
flowchart LR
    USERS([Shoppers])
    ADMINS([OPS / Developers<br/>Entra ID + MFA])
    ONPREM([Customer datacenter])

    FD[Front Door Premium<br/>WAF + CDN]

    subgraph GLOBAL[Persistent layer]
        direction TB
        GOV[Policy · PIM · identities<br/>budgets · Log Analytics]
    end

    subgraph HUB[Hub]
        direction TB
        NAT[NAT Gateway]
        BAS[Azure Bastion · by session]
        ARGO[ArgoCD]
        OBS[Prometheus · Grafana · Loki · Tempo]
        SHARED[Key Vault · ACR · runner]
        AFW[Azure Firewall]
        VPNGW[VPN Gateway · DNS resolver]
    end

    subgraph PROD[Prod]
        direction TB
        AGC[App Gateway for Containers]
        PAKS[AKS + Cilium<br/>reference workload]
        PDATA[PostgreSQL · in-cluster Redis · Blob]
        AGC --> PAKS --> PDATA
    end

    subgraph NONPROD[Non-prod]
        direction TB
        DEV[Dev: AKS + PostgreSQL]
        QA[QA: AKS + PostgreSQL]
    end

    subgraph DATA[Data]
        direction TB
        LAKE[Fabric mirroring<br/>OneLake] --> DWH[Lakehouse] --> BI[Power BI]
        CAT[Purview catalog] -.-> LAKE
    end

    USERS --> AGC
    USERS -.-> FD -.-> AGC
    ONPREM <-.->|VPN| VPNGW
    ADMINS --> BAS
    ARGO -.->|GitOps| PROD
    ARGO -.->|GitOps| NONPROD
    PDATA -.->|mirroring via<br/>VNet data gateway| LAKE

    classDef hub fill:#e7f1fb,stroke:#3b82f6
    classDef prod fill:#e5f4e4,stroke:#16a34a
    classDef nonprod fill:#f9eeda,stroke:#d97706
    classDef glob fill:#f0efec,stroke:#57534e
    classDef ent stroke-dasharray: 6 4,stroke:#94a3b8
    class HUB hub
    class PROD prod
    class NONPROD nonprod
    class GLOBAL glob
    class FD,ONPREM,AFW,VPNGW,QA,DATA,LAKE,DWH,BI,CAT ent
```

The diagram shows the full layout with one subscription per environment (Enterprise Edition). Base Edition runs all environments in one subscription.

## Component catalog

This table is the single list of what is in scope. Other files refer to it rather than repeating it.

| Area | Component | Edition | Upgrade setting | Why the Enterprise Edition component is needed |
| --- | --- | --- | --- | --- |
| IaC | Terraform (azurerm, azuread) orchestrated by Terragrunt, governance included; state backend | `base` | | |
| Subscriptions | One subscription, resource groups per environment; per-env `ARM_SUBSCRIPTION_ID_*` and `ARM_STATE_ACCOUNT_*` variables | `base` | | |
| Subscriptions | One subscription per environment under the management groups | `enterprise` | | Access, policy, quota and blast radius end at a hard boundary when many teams share the platform |
| Governance | Management groups, Azure Policy, exemptions, budget guard, tag inheritance | `base` | | |
| Identity | Entra ID with MFA, PIM and Conditional Access (during the P2 trial), break-glass accounts, Workload Identity, GitHub OIDC | `base` | | |
| Network | Hub and spoke VNets, NSGs, private endpoints, private DNS zones including the AKS API zone | `base` | | |
| Network | NAT Gateway in every VNet for egress | `base` | | |
| Network | AKS outbound type | `base` | `aks.outbound_type` | |
| Network | Azure Firewall with forced tunnelling (`userDefinedRouting`) | `enterprise` | | Regulated customers must filter and log every outbound connection; NAT allows all egress |
| Network | VPN Gateway (active-active), later ExpressRoute | `enterprise` | | Needed once there is an on-premises site to connect |
| Network | DNS Private Resolver with conditional forwarders | `enterprise` | | On-premises machines must resolve private endpoints; useless without a connected site |
| Network | VNet flow logs with Traffic Analytics | `enterprise` | | Network forensics and compliance evidence; ingestion cost grows with traffic |
| Network | DDoS Network Protection | `enterprise` | | Protects public IPs beyond what Front Door's edge covers, at a fixed monthly cost |
| Edge | Application Gateway for Containers (Gateway API), owned by Terraform | `base` | | |
| Edge | Front Door Premium with WAF, CDN and origin lock | `enterprise` | | Public traffic at scale needs a global edge, caching and a WAF in front of every origin |
| Admin access | Private AKS API; `az aks command invoke`; Azure Bastion's AKS tunnel in sessions that need a UI | `base` | | |
| Kubernetes | Private AKS with Azure CNI powered by Cilium, spot user pools, cluster autoscaler, KEDA, VPA recommendations | `base` | `aks.zones`, `aks.sku_tier` | |
| Environments | Dev and a minimal prod; promotion dev → prod | `base` | | |
| Environments | A QA environment between dev and prod | `enterprise` | | Separate test teams and release sign-off need a stable environment that is neither dev nor prod |
| GitOps | ArgoCD on a management cluster, app of apps, ApplicationSets, cluster-secret bridge | `base` | | |
| Supply chain | ACR Premium with mirrored images by digest; Trivy, SBOM, keyless Cosign signing and provenance; Kyverno verification | `base` | | |
| Data | PostgreSQL Flexible Server: Burstable and single zone in dev; General Purpose (`GP_Standard_D2ds_v5`) with zone-redundant HA, geo-redundant backup and 35-day retention in prod ([ADR 0021](../adr/0021-prod-postgresql-general-purpose.md)); point-in-time restore, Entra ID authentication | `base` | `postgres.sku`, `postgres.ha_mode`, `postgres.retention_days`, `postgres.geo_backup` | |
| Data | Larger General Purpose sizes, vaulted long-term backups, read replica | `base` (settings) | `postgres.sku` | Losing a zone or a region must not lose orders; set when the environment's SLA demands it |
| Data | Redis in-cluster, deployed by ArgoCD | `base` | | |
| Data | Azure Managed Redis with private endpoint and Entra ID authentication | `enterprise` | | A cache and task queue shared by many replicas needs managed availability, scaling and patching |
| Data | Blob Storage (ZRS for prod media, LRS in dev, [ADR 0022](../adr/0022-prod-media-zone-redundant-storage.md)) with versioning and soft delete; Terraform state LRS (RA-GZRS in Enterprise Edition) | `base` | `blob.prod_media_redundancy` | |
| Backup | Clusters rebuilt from Git; Azure Backup for AKS for stateful namespaces; timed restore tests | `base` | | |
| Backup | Regional DR (second hub, second prod, ACR geo-replication, second Front Door origin) | `enterprise` | | A regional outage must have a tested recovery path within the stated RTO |
| Backup | On-premises copy over the VPN | `enterprise` | | Exit strategy and protection against a compromised tenant, expected by regulators such as DORA |
| Observability | Azure Monitor, a persistent Log Analytics workspace, Azure Monitor alerts; Prometheus, Loki, Tempo, Alertmanager, Grafana on the management cluster | `base` | | |
| Observability | Azure Managed Grafana | `enterprise` | | One view of Azure and Kubernetes that keeps working when the management cluster fails |
| Security | Defender for Cloud foundational CSPM; Defender for Containers in sessions that switch it on | `base` | | |
| Security | Microsoft Sentinel, customer-managed keys, encryption at host, mTLS between services | `enterprise` | | Regulated data (BaFin, health) needs a SIEM, key control and encryption on every hop |
| FinOps | Tags, budgets, Infracost, OpenCost, cost per session, cost exports | `base` | | |
| Operations | SLOs, burn-rate alerts, runbooks, load test, game-day | `base` | | |
| Operations | Automated remediation with an AI agent | `enterprise` | | Pays off once on-call handles many incidents a month |
| Extensions | Azure Arc fleet management, air-gapped delivery, GPU node pool, data platform (Fabric with PostgreSQL mirroring into OneLake, Purview Unified Catalog, Power BI; see [Data Platform](15-data-platform.md)) | `enterprise` | | Hybrid fleets, disconnected sites, AI workloads and analytics are separate business needs, added when a customer has them |

**Cilium on AKS:** the managed Azure CNI powered by Cilium gives L3/L4 network policies (`networking.k8s.io/v1` `NetworkPolicy`) and the eBPF data plane. It does **not** expose L7 policies, FQDN egress policies, Hubble or ClusterMesh ([Microsoft docs, 26 November 2026](https://learn.microsoft.com/en-us/azure/aks/azure-cni-powered-by-cilium#limitations)). The platform fills those gaps at other layers, not at the CNI: egress is filtered by Azure Firewall when that Enterprise Edition component is added (not by FQDN policy), L7 controls sit at Application Gateway for Containers and Kyverno, and the module's `NetworkPolicy` tests enforce `apiVersion: networking.k8s.io/v1` only. Ingress uses Application Gateway for Containers because managed Azure CNI powered by Cilium does not expose Cilium's Gateway. Both Base Edition and Enterprise Edition use managed Cilium; Microsoft owns upgrades alongside the AKS control plane.

**Redis:** the Enterprise Edition component uses Azure Managed Redis, not Azure Cache for Redis: new Azure Cache for Redis instances have been blocked since 1 October 2026 and the service retires on 30 September 2028.

**Kept from the cloud-agnostic design:** ArgoCD for GitOps and cert-manager for certificates. Keycloak and Vault are replaced by Entra ID and Key Vault on Azure.

Running costs are in [Cost Estimate](14-cost-estimate.md).

## Capacity and design ceiling

The platform is sized to [NFR-04](00-requirements.md): **500 req/s catalog (cacheable) / 50 req/s cart and checkout normal; 5–10× peak** (2,500–5,000 req/s catalog; 250–500 req/s cart and checkout). Front Door Premium absorbs catalog peak at the edge; cart and checkout land on AKS and PostgreSQL. See [Enterprise Components](enterprise-components.md) for the Front Door Premium component.

**Design ceiling:** this platform covers the NFR-04 load targets with the Enterprise Edition components in the catalog above (zone-redundant AKS, GP PostgreSQL with zone-redundant HA, Front Door Premium, Regional DR). Traffic at an order of magnitude above NFR-04 requires a multi-region active/active topology — it is not an add-on to this design.

### PostgreSQL SKU progression

The prod `env.hcl` in ADR 0001 defaults to `GP_Standard_D2ds_v5` (Base Edition prod). NFR-04 sustained cart and checkout load (~50 req/s normal, 250–500 req/s peak) requires more connections:

| SKU | vCores | Approx. max_connections | When |
| --- | --- | --- | --- |
| GP_Standard_D2ds_v5 | 2 | ~100 | Base Edition prod |
| GP_Standard_D4ds_v5 | 4 | ~250 | NFR-04 normal |
| GP_Standard_D8ds_v5 + PgBouncer | 8 | 550 direct + pool | NFR-04 peak |

Tier upgrade within General Purpose is in-place (parameter change). Zone-redundant HA can be enabled on an existing General Purpose server; geo-redundant backup is fixed at creation. Whether Burstable can be changed in place to General Purpose is open until spike SA-02 runs (see the register in [Enterprise Components](enterprise-components.md)); Base Edition prod starts on General Purpose, so it does not depend on the answer ([ADR 0021](../adr/0021-prod-postgresql-general-purpose.md)).

### Read-replica limitation

PostgreSQL Flexible Server supports read replicas, but Saleor's Django ORM does not route reads to a replica without an application-side database router. An infra-only alternative: enable Automatic Persisted Queries (APQ) on the Saleor API (`apq_enabled = true` in Helm values) so catalog GraphQL queries become GET requests that Front Door Premium can cache at the edge. Cart and checkout remain live and bypass the cache. See the APQ note in [Workload Contract](10-workload-contract.md).

### NAT Gateway outbound capacity

Each NAT Gateway public IP supports approximately 64,000 concurrent SNAT tuples. At NFR-04 peak with Celery workers making outbound API calls, the prod spoke NAT Gateway should carry 3–4 public IPs (~192–256k concurrent tuples). This is an `env.hcl.settings.network.nat_gateway_pip_count` value. Base Edition carries 1 PIP (sufficient for Base Edition load).

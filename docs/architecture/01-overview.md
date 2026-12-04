# Azure Reference Architecture

The cloud-agnostic design mapped to Azure, following the landing zone pattern: one subscription per environment in an enterprise, spoke VNets peered to a hub VNet, all PaaS services behind private endpoints. This project runs every environment in a single subscription; see [Subscription Model](02-subscription-model.md).

## Demo and Enterprise

Every component carries one of two tags:

- **Demo:** the components this project will build and deploy. Together they form a thin but complete slice of the design: governance, a private hub and spoke, GitOps, a running workload, observability, supply-chain security and tested backups. The Demo is a **blueprint of the Enterprise design at a size one engineer can run on a personal budget**, not a throwaway demo; it must grow into the Enterprise version by extension (a profile, variables, added stacks), never by redesign.
- **Enterprise:** **in the repository, never deployed** in this project. Every Enterprise component has a real Terraform module and a stack folder in the tree, and `terraform/live/_profiles/enterprise.hcl` lists them with their sizing. The modules carry the same tests, policy checks and CI jobs as Demo modules, but nothing in this project runs `apply` on them against Azure. Making the platform Enterprise is a matter of plugging them in through the profile, not writing new code. See [ADR 0001 — Enterprise modules in the repository](../adr/0001-enterprise-modules-in-repo.md), accepted 2026-12-03.

Every Enterprise resource that would be created carries the existing `profile` tag with value `enterprise`. Four independent guards keep any Enterprise resource from being deployed to this subscription by accident (the `demo.hcl` deployment list, a `check-units.sh` CI rule, a Conftest rule on the plan JSON, and an Azure Policy with effect **Deny** assigned to the subscription); the guards are listed in [Deployment Control](06-deployment-control.md) and the policy is defined in [Governance](04-governance-enterprise-layer.md).

In the diagram, solid boxes are Demo and dashed boxes are Enterprise.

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

The diagram shows the enterprise layout with one subscription per environment. This project runs the Demo part of it inside one subscription.

## Component catalog

This table is the single list of what is in scope. Other files refer to it rather than repeating it.

| Area | Component | Tag | Why it is needed at scale (Enterprise only) |
| --- | --- | --- | --- |
| IaC | Terraform (azurerm, azuread) orchestrated by Terragrunt, governance included; state backend | Demo | |
| Subscriptions | One subscription, resource groups per environment, compensating controls | Demo | |
| Subscriptions | One subscription per environment under the management groups | Enterprise | Access, policy, quota and blast radius end at a hard boundary when many teams share the platform |
| Governance | Management groups, Azure Policy, exemptions, budgets, tag inheritance | Demo | |
| Identity | Entra ID with MFA, PIM and Conditional Access (during the P2 trial), break-glass accounts, Workload Identity, GitHub OIDC | Demo | |
| Network | Hub and spoke VNets, NSGs, private endpoints, private DNS zones including the AKS API zone | Demo | |
| Network | NAT Gateway in every VNet for egress | Demo | |
| Network | Azure Firewall with forced tunnelling (`userDefinedRouting`) | Enterprise | Regulated customers must filter and log every outbound connection; NAT allows all egress |
| Network | VPN Gateway (active-active), later ExpressRoute | Enterprise | Needed once there is an on-premises site to connect |
| Network | DNS Private Resolver with conditional forwarders | Enterprise | On-premises machines must resolve private endpoints; useless without a connected site |
| Network | VNet flow logs with Traffic Analytics | Enterprise | Network forensics and compliance evidence; ingestion cost grows with traffic |
| Network | DDoS Network Protection | Enterprise | Protects public IPs beyond what Front Door's edge covers, at a fixed monthly cost a demo cannot justify |
| Edge | Application Gateway for Containers (Gateway API), owned by Terraform | Demo | |
| Edge | Front Door Premium with WAF, CDN and origin lock | Enterprise | Public traffic at scale needs a global edge, caching and a WAF in front of every origin |
| Admin access | Private AKS API; `az aks command invoke`; Azure Bastion's AKS tunnel in sessions that need a UI | Demo | |
| Kubernetes | Private AKS with Azure CNI powered by Cilium, single zone, spot user pools, Free tier, cluster autoscaler, KEDA, VPA recommendations | Demo | |
| Kubernetes | Three availability zones, on-demand system pools, Standard tier with the uptime SLA | Enterprise | A zone failure must not take the shop down; the SLA is contractual for customer-facing systems |
| Environments | Dev and a minimal prod; promotion dev → prod | Demo | |
| Environments | A QA environment between dev and prod | Enterprise | Separate test teams and release sign-off need a stable environment that is neither dev nor prod |
| GitOps | ArgoCD on a management cluster, app of apps, ApplicationSets, cluster-secret bridge | Demo | |
| Supply chain | ACR Premium with mirrored images by digest; Trivy, SBOM, keyless Cosign signing and provenance; Kyverno verification | Demo | |
| Data | PostgreSQL Flexible Server, Burstable, single zone, point-in-time restore, Entra ID authentication | Demo | |
| Data | Zone-redundant HA, 35-day retention, geo-redundant backup, vaulted long-term backups, read replica | Enterprise | Losing a zone or a region must not lose orders; retention is set by audit and legal rules |
| Data | Redis in-cluster, deployed by ArgoCD | Demo | |
| Data | Azure Managed Redis with private endpoint and Entra ID authentication | Enterprise | A cache and task queue shared by many replicas needs managed availability, scaling and patching |
| Data | Blob Storage (LRS) with versioning and soft delete; Terraform state RA-GZRS | Demo | |
| Data | RA-GZRS for prod media with point-in-time restore | Enterprise | Customer uploads must survive a regional outage |
| Backup | Clusters rebuilt from Git; Azure Backup for AKS for stateful namespaces; timed restore tests | Demo | |
| Backup | Regional DR (hub-dr, prod-dr, ACR geo-replication, second Front Door origin) | Enterprise | A regional outage must have a tested recovery path within the stated RTO |
| Backup | On-premises copy over the VPN | Enterprise | Exit strategy and protection against a compromised tenant, expected by regulators such as DORA |
| Observability | Azure Monitor, a persistent Log Analytics workspace, Azure Monitor alerts; Prometheus, Loki, Tempo, Alertmanager, Grafana on the management cluster | Demo | |
| Observability | Azure Managed Grafana | Enterprise | One view of Azure and Kubernetes that keeps working when the management cluster fails |
| Security | Defender for Cloud foundational CSPM; Defender for Containers in sessions that switch it on | Demo | |
| Security | Microsoft Sentinel, customer-managed keys, encryption at host, mTLS between services | Enterprise | Regulated data (BaFin, health) needs a SIEM, key control and encryption on every hop |
| FinOps | Tags, budgets, Infracost, OpenCost, cost per session, cost exports | Demo | |
| Operations | SLOs, burn-rate alerts, runbooks, load test, game-day | Demo | |
| Operations | Automated remediation with an AI agent | Enterprise | Pays off once on-call handles many incidents a month |
| Extensions | Azure Arc fleet management, air-gapped delivery, GPU node pool, data platform (Fabric with PostgreSQL mirroring into OneLake, Purview Unified Catalog, Power BI; see [Data Platform](15-data-platform.md)) | Enterprise | Hybrid fleets, disconnected sites, AI workloads and analytics are separate business needs, added when a customer has them |

**Cilium on AKS:** the managed Azure CNI powered by Cilium gives L3/L4 network policies (`networking.k8s.io/v1` `NetworkPolicy`) and the eBPF data plane, but **not** L7 policies, **not** FQDN egress policies, **not** Hubble observability and **not** ClusterMesh — those remain Cilium Enterprise or BYOC Cilium features ([Microsoft docs, 26 November 2026](https://learn.microsoft.com/en-us/azure/aks/azure-cni-powered-by-cilium#limitations)). The Demo is designed around that: egress is filtered by Azure Firewall in the Enterprise design (not by FQDN policy), L7 controls sit at Application Gateway for Containers and Kyverno, and the module's `NetworkPolicy` tests enforce `apiVersion: networking.k8s.io/v1` only. Ingress uses Application Gateway for Containers because managed Azure CNI powered by Cilium does not expose Cilium's Gateway. Bring-your-own Cilium remains an option if the full Cilium feature set is required; the switch is an ADR and a module change, not a redesign.

**Redis:** Enterprise uses Azure Managed Redis, not Azure Cache for Redis: new Azure Cache for Redis instances have been blocked since 1 October 2026 and the service retires on 30 September 2028.

**Kept from the cloud-agnostic design:** ArgoCD for GitOps and cert-manager for certificates. Keycloak and Vault are replaced by Entra ID and Key Vault on Azure.

Running costs are in [Cost Estimate](14-cost-estimate.md).

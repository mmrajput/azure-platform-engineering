# Threat Model

*Owner: Mahmood Rajput · Status: planned · ADRs: [0015](../adr/0015-aks-encryption-at-host.md) · Requirements: CR-02, CR-03, CR-05*

This document is the platform team's risk treatment record for ISO 27001 (CR-02 — A.5.15, A.8.24, A.8.28), DORA ICT risk management (CR-03 — Art. 9), and NIS2 risk management (CR-05 — Art. 21). It records what the platform protects, from whom, across which trust boundaries, and how each identified threat is handled. For the security controls referenced here, start with [Security](11-security.md); do not look for control detail in this file.

---

## 1. Scope and assumptions

### In scope

- Azure platform infrastructure: subscription, management groups, resource groups, Entra ID identities (managed identities, PIM, break-glass accounts), Azure Policy, RBAC
- Hub and spoke network: VNets, NSGs, private endpoints, private DNS zones, NAT Gateway, Azure Bastion, Application Gateway for Containers
- AKS clusters: management cluster (ArgoCD, Grafana, Prometheus, Loki, Tempo) and spoke clusters (dev, prod)
- CI/CD pipeline: GitHub Actions workflows, OIDC federated credentials, hub runner (Azure Container Apps job in hub VNet)
- GitOps delivery: GitHub repository, ArgoCD AppProjects and ApplicationSets
- Supply chain: ACR (session-scoped), ghcr.io canonical store, Cosign (keyless), Trivy, Syft, Kyverno
- Reference workload: Saleor — Next.js storefront (SSR, calls the API), Django API and Celery workers, Saleor dashboard (browser app, calls the API), PostgreSQL Flexible Server, Blob storage, in-cluster Redis (Azure Managed Redis in Enterprise Edition)
- Persistent layer: three Key Vaults (`kv-hub-*`, `kv-dev-*`, `kv-prod-*`), Log Analytics workspace, Terraform state account (`sttfstatep6k1gb`)
- Defender for Cloud (foundational CSPM always; Defender for Containers in live sessions)
- Our configuration of GitHub and Entra ID: branch protection rules, Actions `permissions:`, OIDC subjects, CODEOWNERS, Conditional Access policies, PIM assignments

### Out of scope

- Application source code (Saleor's codebase — application team responsibility)
- Azure's own infrastructure: physical datacenters, hypervisor, network fabric (covered by BSI C5:2020 attestation, CR-06)
- Microsoft Entra ID and GitHub platforms themselves (Microsoft / GitHub responsibility); our configuration of them is in scope
- End-user devices and browsers
- ghcr.io platform security
- Application-layer account takeover (stolen Saleor credentials, session hijacking) — application team responsibility; platform-level credential stuffing via bot volume is modeled at TB-01

### Key assumptions

- Primary reference customer: regulated German insurer, bank, or health provider under DORA/BaFin, NIS2/KRITIS, and DSGVO.
- Enterprise Edition is assumed for the regulated customer. Base Edition differences in disposition are noted per CON-06 (Base Edition holds no production customer data).
- No production deployment exists yet; ratings reflect the target production state.
- PIM and Conditional Access are licensed (Entra ID P2). Where the fallback (no PIM) changes a rating, that is noted.
- The engineer is the sole platform owner in Base Edition (ADR 0002); threat ratings for insider risk reflect a small Enterprise team.
- Region: West Europe (Netherlands) primary + North Europe (Ireland) DR per ADR 0013; the sandbox runs in Sweden Central (ADR 0016). All three regions are EU/EEA; satisfies DSGVO Art. 44–49.
- The repository is public. Architecture disclosure is accepted by design; no confidential design data is committed.

---

## 2. Assets

| Asset | Location | Classification | Regulatory basis | Notes |
| --- | --- | --- | --- | --- |
| Customer personal data | PostgreSQL Flexible Server (dev / prod) | Restricted — DSGVO personal data | Art. 5(1)(f), Art. 32 | Shopping history, name, address. **Payment card data is out of scope; if a workload stores it, PCI DSS applies and this model must be extended.** |
| Media uploads (PII possible) | Blob storage (Saleor media container) | Restricted — DSGVO | Art. 5(1)(f) | Profile images, product photos; may contain PII |
| Backups and recovery data | Backup vault, Blob versioned container, PITR snapshots, on-prem copy (EE) | Restricted | Art. 32, NFR-02/03 | PITR 7–35 days; Blob versioning + soft delete; Azure Backup for AKS; on-prem pull copy via VPN (EE). See [13-storage-backup-dr.md](13-storage-backup-dr.md) |
| Secrets and keys | Azure Key Vault (3 vaults, persistent) | Secret | — | pg-admin-password, Grafana OIDC secret, ArgoCD GitHub App private key |
| Terraform state | Storage account (`sttfstatep6k1gb`) | Confidential | — | Resource IDs, annotations, role assignment IDs; no plaintext secrets by design |
| Signed container images | ACR (session) + ghcr.io (persistent) | Internal | — | Keyless Cosign signature, SBOM, build provenance |
| Git repository and CI/CD workflows | GitHub (public repo) | Internal | — | Infrastructure as code, Kubernetes workload definitions, OIDC credential subjects |
| Audit logs | Log Analytics workspace (persistent, `rg-hub-monitoring`) | Confidential | Art. 30, Art. 33, NFR-07 | Activity Log, Entra sign-in log, Key Vault diagnostic log; 13-month retention |
| AKS control planes | Private API server (management + spoke clusters) | Restricted | — | API server access = full cluster control |
| Entra identities and RBAC assignments | Entra ID tenant | Restricted | — | Managed identities, PIM-eligible roles, break-glass accounts |
| Kubernetes workload identities | Entra ID + AKS | Confidential | — | Federated credentials binding pod service accounts to Azure identities |

---

## 3. Actors and threat agents

| Actor | Description | Azure access | Trust level |
| --- | --- | --- | --- |
| External attacker | Unauthenticated internet user probing public endpoints | None | Untrusted |
| Shopper | End user authenticated to Saleor storefront | App-layer session only | External, low trust |
| Shop staff | Merchant using the Saleor dashboard for order management and catalog operations. Dashboard is a confirmed chart component (`10-workload-contract.md`). Access path: TB-01 → TB-02 → dashboard pod → TB-04. | App-layer session only | External, privileged (application layer — customer and order data) |
| Application team member | Developer with read/write access to repo; submits PRs | GitHub repo (branches) | Low internal |
| Platform engineer | Sole admin; activates PIM, runs applies, manages Key Vault | Entra P2 + PIM → Owner on resource groups | High internal |
| Platform approver | PIM activation approver (`adm-approver` account) | Entra — approval rights only | High internal |
| Compromised developer or CI identity | Threat scenario: stolen or abused identity pushing code or workflow | Same as developer or CI MI | Adversarial |
| Compromised dependency / upstream image | Supply chain attack via upstream package, image, or Helm chart | Executes in pods | Adversarial |
| Compromised workload pod | Pod that has been exploited (RCE, injection) | Pod identity + network | Adversarial |
| Malicious insider (privileged) | Engineer or break-glass account acting against policy | Full admin access | Adversarial |
| `sp-claude-reader` | AI assistant identity; read-only in Azure; holds a GitHub token that can create branches and open PRs (see [18-claude-code-setup.md](18-claude-code-setup.md)) | Reader + Cost Management Reader on resource groups only | Low internal |

---

## 4. Trust boundaries

| ID | Boundary | From | To | Control at boundary |
| --- | --- | --- | --- | --- |
| TB-01 | Internet → Ingress | Unauthenticated internet | AGC (Base) / Front Door Premium (EE) | TLS termination; WAF + bot rules (EE); X-FDID origin lock (EE); NSG rules; credential-stuffing / bot volume stays at this layer |
| TB-02 | Ingress → Workload pods | AGC | Storefront / API / Dashboard pods | HTTPRoute rules; Pod Security Standards "restricted"; default-deny NetworkPolicy |
| TB-03 | Pod ↔ Pod (east-west) | Any pod | Any pod same or different namespace | Default-deny NetworkPolicy (Cilium L3/L4); no lateral movement without explicit allow |
| TB-04 | Workload → Data services | Saleor API and Celery workers | PostgreSQL, Key Vault, Blob, Redis | Private endpoints; password auth via CSI mount for PostgreSQL (ADR 0007); Workload Identity for Key Vault and Blob; NSG on endpoint subnets |
| TB-05 | GitHub Actions → ARM | GitHub-hosted / hub runner | Azure Resource Manager | OIDC federated credential (environment-scoped subject); Contributor on resource group only; no standing credentials |
| TB-06 | Hub runner → spoke data planes | Hub runner (ACA in hub VNet) | Private AKS API, PostgreSQL, Key Vault | Runner MI holds AcrPull only; per-job OIDC sign-in; private DNS resolution |
| TB-07 | Upstream → ACR → Cluster (supply chain) | ghcr.io upstream | ACR → AKS pods via Kyverno admission | `oras cp` by digest; `cosign copy` preserving signature; Kyverno verifies signature + SBOM + provenance (workload NS); digest-only (platform NS) |
| TB-08 | Git → ArgoCD (GitOps delivery) | GitHub repo via GitHub App (read-only; key in hub Key Vault, ADR 0003) | ArgoCD on management cluster → spoke clusters | AppProject repo + destination restrictions; Entra SSO on ArgoCD; no local admin; no ArgoCD ingress |
| TB-09 | Engineer → control plane (humans only) | Platform engineer (Entra) | Azure control plane (ARM) / AKS API (Bastion or cmd invoke) | MFA + Conditional Access; PIM time-limited role; Bastion (no public SSH); private AKS API; Azure RBAC for Kubernetes |
| TB-10 | CI/CD → Terraform state | GitHub Actions / hub runner | Storage account (`sttfstatep6k1gb`) | Entra-only auth; versioning + soft delete; delete lock; named identities only |
| TB-11 | Management cluster ↔ Workload clusters **(bidirectional)** | ArgoCD (mgmt cluster) → spoke clusters; spoke cluster telemetry → mgmt cluster | Spoke AKS API; Loki / Prometheus on mgmt cluster | ArgoCD uses its own workload identity (not TB-09); RBAC Cluster Admin scoped to spoke cluster resource only; AppProject destination restrictions; Kyverno admission on every pod creation. Telemetry flow carries metrics, logs, and traces that **may contain personal data** (request paths, labels). |
| TB-12 | On-premises → Hub **(EE only)** | Customer datacenter | Hub VNet | VPN Gateway + IPsec/IKEv2; DNS Private Resolver; no path exists in Base Edition (CON-06) |
| TB-13 | Cluster egress → Internet | AKS pods (all in namespace) | Internet | NAT Gateway (Base, all outbound permitted from pods allowed by NetworkPolicy); Azure Firewall + FQDN allow-list (EE) |
| TB-14 | Backup and recovery data | PostgreSQL, Blob, AKS workloads | Backup vault, PITR snapshots, Blob versions; on-prem pull copy (EE) | Soft delete + purge protection; delete lock on prod data; ZRS replication for prod media (RA-GZRS in Enterprise Edition); on-prem copy is a **pull** from the customer datacenter over VPN — push from Azure is rejected; restore integrity verified by timed restore session |
| TB-15 | Engineering tooling → Platform | Claude Code (`sp-claude-reader`), MCP servers, Azure DevOps | Azure control plane (read), GitHub repo (branch + PR), Azure DevOps Boards (write) | `sp-claude-reader`: Reader on RGs only; `block-prod.sh` blocks prod writes; Claude Code GitHub token creates branches and opens PRs — CODEOWNERS and PR review are the gate; Azure DevOps MCP writes work items; prompt injection via repo content is a modeled threat |

---

## 5. Data flow diagrams

### Diagram A — Runtime: shopper and shop staff → data → egress (TB-01 through TB-04, TB-13)

The Next.js storefront renders server-side and calls the Saleor API; it does not connect to data services directly. The Saleor dashboard is a browser app that calls the API; it does not connect to data services directly. Only the Saleor API, Celery workers, and the migration Job reach PostgreSQL, Key Vault, Blob, and Redis.

```mermaid
flowchart TB
    SHOP([Shopper])
    STAFF([Shop staff])

    subgraph TB01["TB-01 · Internet → Ingress"]
        FD["Front Door Premium + WAF\n← Enterprise Edition"]
        AGC["App Gateway for Containers\nTLS termination · NSG"]
    end

    subgraph TB02_03["TB-02 · Ingress → Pods   ·   TB-03 · Pod ↔ Pod (default-deny NetworkPolicy)"]
        subgraph NS["saleor namespace"]
            STORE["Next.js storefront\n(SSR → calls API)"]
            API["Saleor API + Celery workers"]
            DASH["Saleor dashboard\n(browser app → calls API)"]
        end
    end

    subgraph TB04["TB-04 · API and workers → Data services  (private endpoints)"]
        PG[("PostgreSQL\nFlexible Server")]
        KV["Key Vault"]
        BLOB[("Blob storage")]
        REDIS["Redis\n(in-cluster / Azure Managed EE)"]
    end

    subgraph TB13["TB-13 · Cluster egress → Internet  (any pod)"]
        NAT["NAT Gateway (Base)\nAzure Firewall + FQDN rules (EE)"]
    end

    SHOP -->|"HTTPS"| FD
    STAFF -->|"HTTPS (dashboard)"| FD
    FD -->|"X-FDID origin lock (EE)\ndirect in Base Edition"| AGC
    AGC -->|"HTTPRoute"| STORE
    AGC -->|"HTTPRoute"| API
    AGC -->|"HTTPRoute"| DASH

    API -->|"password via CSI mount\n(ADR 0007)"| PG
    API -->|"Workload Identity · CSI mount"| KV
    API -->|"Workload Identity · private EP"| BLOB
    API -->|"in-cluster TCP"| REDIS

    STORE -->|"outbound (any pod)"| NAT
    API -->|"outbound (any pod)"| NAT
    DASH -->|"outbound (any pod)"| NAT
```

### Diagram B — Delivery and admin: CI/CD, GitOps, state, engineer, tooling (TB-05 through TB-15)

ArgoCD authenticates to spoke clusters using its own workload identity; it does not use the engineer's TB-09 path.

```mermaid
flowchart LR
    ENG([Platform engineer])
    DEV([App team])
    GHCR[ghcr.io upstream]
    GHA["GitHub Actions\nOIDC workflows"]
    CLAUDE["Claude Code + MCP\nsp-claude-reader"]
    ONPREM["Customer datacenter\n(Enterprise Edition only)"]
    DATA["Data layer\nPostgreSQL · Blob\nsee Diagram A"]

    ARGO["ArgoCD\nmanagement cluster\nown workload identity"]

    subgraph TB07["TB-07 · Supply chain: Upstream → ACR → Cluster"]
        ACR["ACR (session-scoped)"]
        KYV["Kyverno admission\nsignature + SBOM + provenance"]
    end

    subgraph TB08["TB-08 · Git → ArgoCD (GitOps delivery)"]
        REPO["GitHub repo\nGitHub App (read-only)\nkey in hub Key Vault — ADR 0003"]
    end

    subgraph TB11["TB-11 · Mgmt cluster ↔ Workload clusters (bidirectional)"]
        SPOKE["Spoke AKS API\n(Kubernetes API only)"]
    end

    subgraph TB09["TB-09 · Engineer → Control plane (humans only)"]
        ENTRA["Entra ID\nMFA + Conditional Access"]
        PIM_["PIM · time-limited role"]
        BAST["Bastion / cmd invoke\nno public SSH"]
    end

    subgraph TB05_10["TB-05 GHA → ARM   ·   TB-10 CI/CD → TF state"]
        ARM["Azure control plane\n(Resource Manager)"]
        STATE["TF state account\nEntra-only auth · versioning"]
    end

    subgraph TB06["TB-06 · Hub runner → spoke data planes (private)"]
        HUB_RUNNER["Hub runner\nACA job · hub VNet\nAcrPull only"]
    end

    subgraph TB12["TB-12 · On-premises → Hub VNet (Enterprise Edition only)"]
        VPN["VPN Gateway\nIPsec / IKEv2 → hub VNet"]
    end

    subgraph TB14["TB-14 · Backup and recovery data"]
        BKUP["Backup vault · PITR · Blob versions\nZRS replication (RA-GZRS in EE)"]
    end

    subgraph TB15["TB-15 · Engineering tooling → Platform"]
        TOOL_ID["sp-claude-reader: Reader on RGs (Azure)\nGitHub token: branch + PR\nDevOps MCP: writes work items\nprompt injection → CODEOWNERS gate"]
    end

    GHCR -->|"oras cp + cosign copy (by digest)"| ACR
    ACR --> KYV -->|"workload NS admission"| SPOKE

    DEV --> REPO
    REPO -->|"GitHub App poll / webhook"| ARGO
    ARGO -->|"workload identity\nRBAC Cluster Admin (cluster scope only)"| SPOKE
    SPOKE -->|"telemetry: Alloy → Loki / Prometheus\nmay contain personal data"| ARGO

    ENG --> ENTRA --> PIM_ --> BAST
    BAST -->|"Azure control plane"| ARM
    BAST -->|"private K8s API"| SPOKE

    GHA -->|"OIDC token\nhub/network, hub/shared-services"| ARM
    GHA -->|"dispatches apply jobs"| HUB_RUNNER
    HUB_RUNNER -->|"per-job OIDC → ARM"| ARM
    HUB_RUNNER -->|"private K8s API (TB-06)"| SPOKE
    HUB_RUNNER -->|"Entra Blob auth"| STATE

    ONPREM -->|"IPsec tunnel"| VPN
    ONPREM -->|"read-only pull over VPN (EE)"| DATA

    DATA -->|"PITR · Blob versions\nAzure Backup"| BKUP

    CLAUDE --> TOOL_ID
    TOOL_ID -->|"az read · kubectl read"| ARM
    TOOL_ID -->|"GitHub token: branch + PR"| REPO
```

---

## 6. Threat register

**Ratings:** L = likelihood (1 unlikely, 2 possible, 3 likely); I = impact (1 low, 2 medium, 3 high). Rated for the primary reference customer (regulated German insurer/bank/health provider) on Enterprise Edition. Base Edition differences noted in Disposition. A one-line rationale follows the rating where non-obvious.

### TB-01 · Internet → Ingress

| ID | Element | STRIDE | Threat | L | I | Disposition | Control / Reference | Edition |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| TM-01 | AGC public endpoint | S | Attacker forges request origin to bypass the Front Door origin lock and reach AGC directly. | 1 | 2 | Mitigated (EE); Accepted risk (Base) | EE: X-FDID header ACL + `AzureFrontDoor.Backend` NSG service tag ([11-security.md](11-security.md) network layer, [enterprise-components.md](enterprise-components.md) Front Door). Base: AGC reachable directly from internet; accepted — [11-security.md](11-security.md) accepted risks "Egress filtering, WAF and origin lock". | Base / EE |
| TM-02 | WAF / AGC | T | Injection attacks (SQLi, XSS, path traversal) in HTTP request bodies. | 2 | 2 | Mitigated (EE); Accepted risk (Base) | EE: Front Door WAF managed rule set. Base: application-layer validation is workload responsibility; no WAF — same accepted risk entry. | Base / EE |
| TM-03 | Public IP | D | Volumetric DDoS or resource exhaustion against the public IP or AGC frontend. | 2 | 2 | Accepted risk | No DDoS Network Protection in Base Edition. EE: DDoS Network Protection plan ([enterprise-components.md](enterprise-components.md)). Accepted risk: [11-security.md](11-security.md) "DDoS Network Protection". | Base / EE |
| TM-04 | AGC / storefront login | E | Bot-driven credential stuffing or automated account takeover against the storefront login page. | 2 | 3 | Accepted risk (Base); Mitigated (EE) | EE: Front Door WAF bot protection rules. Base: no bot filtering — accepted risk: [11-security.md](11-security.md) "Egress filtering, WAF and origin lock". | Base / EE |
| TM-48 | Saleor dashboard | S | Dashboard login page is internet-reachable with no additional access restriction beyond the Saleor application login; shop staff (privileged application-layer role managing orders and catalog) are exposed to phishing and credential stuffing without an extra authentication layer or IP restriction. | 2 | 2 | Gap (Base, phase 4) | No IP allow-list or separate authentication layer in Base Edition. Proposed remedy: IP allow-list at AGC NSG, or deploy dashboard on an internal-only HTTPRoute reachable via Bastion / VPN. See §7. | Base |

### TB-02 · Ingress → Workload pods

| ID | Element | STRIDE | Threat | L | I | Disposition | Control / Reference | Edition |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| TM-05 | Django (API / dashboard) | S | Attacker forges `X-Forwarded-For` or `Host` headers to bypass Django CSRF / `ALLOWED_HOSTS` checks and reach the dashboard. | 1 | 2 | Mitigated | Trusted proxy IPs limited to AGC subnet CIDR in `ALLOWED_HOSTS` and `CSRF_TRUSTED_ORIGINS`; `SECURE_PROXY_SSL_HEADER` set ([10-workload-contract.md](10-workload-contract.md)). | Base |
| TM-06 | AGC | D | High request volume from one IP exhausts AGC connection capacity. | 2 | 1 | Accepted risk | No per-IP rate limiting configured at AGC in Base Edition beyond platform defaults. EE: Front Door WAF rate rules. | Base |
| TM-07 | Pod spec | E | Misconfigured pod spec allows privileged container escape. | 1 | 3 | Mitigated | Azure Policy add-on enforces Pod Security Standards baseline from cluster creation; Kyverno "restricted" profile blocks privilege escalation, adds read-only root FS ([11-security.md](11-security.md) admission layer). | Base |

### TB-03 · Pod ↔ Pod (east-west)

| ID | Element | STRIDE | Threat | L | I | Disposition | Control / Reference | Edition |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| TM-08 | Namespace boundary | T | Compromised pod attempts lateral movement to a different namespace or service. | 2 | 3 | Mitigated | Default-deny NetworkPolicy in every namespace enforced by Cilium L3/L4; Kyverno rejects a namespace that lacks a NetworkPolicy ([11-security.md](11-security.md) network layer). | Base |
| TM-09 | In-cluster traffic | I | Traffic between pods on the same node is readable by another pod on the same node. | 1 | 2 | Accepted risk | No mTLS in Base Edition. EE: Cilium mutual authentication or service mesh. Accepted risk: [11-security.md](11-security.md) "mTLS between services". | Base / EE |
| TM-49 | Pod service account | E | A pod with an automatically mounted service account token uses it to query or modify the Kubernetes API beyond its intended scope. | 1 | 3 | Mitigated | `automountServiceAccountToken: false` enforced by Kyverno on all workload pods; no default token mounted ([11-security.md](11-security.md) identity and secrets — no automatically mounted ServiceAccount tokens). | Base |

### TB-04 · Workload → Data services

| ID | Element | STRIDE | Threat | L | I | Disposition | Control / Reference | Edition |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| TM-10 | Workload identity | S | Compromised pod impersonates another pod's workload identity to access its data service. | 1 | 3 | Mitigated | One federated credential per pod/service account; Key Vault roles scoped to named identity; NSG restricts endpoint subnet to node subnet CIDRs only ([11-security.md](11-security.md) identity and secrets). | Base |
| TM-11 | PostgreSQL password | I | PostgreSQL password exposed from pod filesystem or environment variables. | 1 | 3 | Mitigated | CSI driver mounts secret to tmpfs (pod lifetime only); no Kubernetes Secret materialized unless chart requires it; secret never lands in Terraform state (ADR 0005, ADR 0003). | Base |
| TM-12 | Data exfiltration | I | Compromised pod queries the database or Blob and exfiltrates data to an external endpoint. | 2 | 3 | Accepted risk (Base); Mitigated (EE) | Private endpoints and NSG limit access to node subnet; Workload Identity scopes query rights to workload's own data. No L7 or FQDN egress control in Base Edition blocks exfiltration over permitted ports. EE: Azure Firewall application rules. Accepted risk (Base): [11-security.md](11-security.md) "Egress filtering, WAF and origin lock". | Base / EE |
| TM-13 | PostgreSQL / Blob data | D | Deletion or ransomware encrypts or deletes production data. | 1 | 3 | Mitigated | Soft delete + purge protection on Key Vault (ADR 0003); Blob versioning + soft delete; delete lock on prod resource groups; PITR on PostgreSQL ([13-storage-backup-dr.md](13-storage-backup-dr.md)). | Base |
| TM-14 | Key Vault / Blob | E | Over-privileged workload identity reads another workload's secrets or Blob containers. | 1 | 3 | Mitigated | Per-workload identity; Key Vault roles scoped per secret at Enterprise scale; NSG limits access to named node subnets ([11-security.md](11-security.md) identity and secrets). | Base |
| TM-50 | In-cluster Redis | I | Any pod with network access to the Redis port can read or write cache data without credentials; session tokens or cached customer data could be exfiltrated or poisoned. | 1 | 2 | Gap (Base); Mitigated (EE) | Base: default-deny NetworkPolicy limits Redis access to pods with an explicit allow rule, but no authentication or TLS on the connection. EE: Azure Managed Redis with Entra ID auth replaces in-cluster Redis. See §7. | Base / EE |

### TB-05 · GitHub Actions → ARM

| ID | Element | STRIDE | Threat | L | I | Disposition | Control / Reference | Edition |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| TM-15 | OIDC token exchange | S | Attacker forges or replays an OIDC token to assume a CI managed identity. | 1 | 3 | Mitigated | OIDC tokens are short-lived (verify: 5 min default); subject must name the exact GitHub environment; a missing `environment:` block fails with AADSTS700016 ([11-security.md](11-security.md) GitHub OIDC table). | Base |
| TM-16 | CI workflow | T | Malicious or compromised workflow modifies infrastructure via ARM beyond its authorized scope. | 1 | 3 | Mitigated | CODEOWNERS on `terraform/`, `gitops/`, `policy/`, `.github/`; every change goes through a PR with required status checks and the engineer's self-review, and Claude Code never merges (see [PR review policy](11-security.md#pr-review-policy)); the `release-please` workflow holds `contents: write` and `pull-requests: write` on `main` only, with a SHA-pinned Action and no Azure access (it acts with a PAT, so the PAT's scope is the effective limit; narrowed in AB#51); CI identity holds Contributor on RG only; Azure Policy rejects non-compliant resource shapes ([11-security.md](11-security.md), [06-deployment-control.md](06-deployment-control.md)). | Base |
| TM-17 | CI managed identity | E | CI identity used to create a role assignment that widens its own scope. | 1 | 3 | Mitigated | Contributor role cannot create role assignments (requires Owner or User Access Administrator); security alert fires on role assignment created outside CI ([11-security.md](11-security.md) phase 2 security alerts). | Base |
| TM-51 | Third-party GitHub Action | T | A third-party Action referenced in a workflow is compromised at its source; without SHA pinning, a tag change delivers malicious code into the CI runner with the job's OIDC identity. | 1 | 3 | Mitigated | All third-party Actions pinned to a full commit SHA ([11-security.md](11-security.md) phase 1 GitHub hardening); tag changes are not followed; Dependabot / Renovate tracks SHA updates. | Base |

### TB-06 · Hub runner → spoke data planes

| ID | Element | STRIDE | Threat | L | I | Disposition | Control / Reference | Edition |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| TM-18 | Hub runner MI | S | Rogue GitHub Actions job obtains the hub runner's managed identity token for lateral movement into spoke resources. | 1 | 2 | Mitigated | Runner MI holds AcrPull only; each job signs in with its own environment OIDC identity; runner serves only the repository's own branches (fork PRs require approval) ([08-deployment-workflow.md](08-deployment-workflow.md)). | Base |
| TM-19 | Runner image | T | Hub runner image is compromised to inject malicious commands into an apply job. | 1 | 3 | Mitigated | Runner image pulled from ghcr.io by digest (images.lock); ACR Policy add-on enforces digest; digest pinned by the platform team (ADR 0006, [08-deployment-workflow.md](08-deployment-workflow.md)). | Base |

### TB-07 · Upstream → ACR → Cluster (supply chain)

| ID | Element | STRIDE | Threat | L | I | Disposition | Control / Reference | Edition |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| TM-20 | ghcr.io image | S | Attacker replaces an upstream image at the same tag in ghcr.io before the platform copies it. | 1 | 3 | Mitigated | `images.lock` pins every image by digest; `oras cp` copies by digest preserving signature; tag changes are ignored (ADR 0006). | Base |
| TM-21 | Image layers | T | Image layers contain malicious code or a known CVE at copy time. | 2 | 3 | Mitigated | Trivy scan in `release-images` workflow; SBOM by Syft; build provenance via Cosign SLSA; Kyverno rejects unsigned or unattested images in workload namespaces ([11-security.md](11-security.md) supply chain layer). | Base |
| TM-22 | Cosign signature | T | Signature stripped or replaced between ghcr.io and ACR. | 1 | 3 | Mitigated | `cosign copy` preserves the signature and its binding to the image digest; signature is over the digest, not the tag (ADR 0006). | Base |
| TM-23 | Kyverno scope | E | Unsigned platform add-on image admitted to a workload namespace and inheriting its workload identity. | 1 | 3 | Mitigated | Kyverno scope split: workload namespaces require signature + SBOM + provenance; platform namespaces require ACR digest only; a namespace without either label is rejected by a third policy ([08-deployment-workflow.md](08-deployment-workflow.md) Kyverno enforcement scope). | Base |
| TM-52 | Helm chart registry | T | A malicious upstream Helm chart version is served by a compromised chart registry; ArgoCD applies it without chart signature verification, introducing a malicious workload or privilege escalation. | 1 | 3 | Gap (Base) | Chart versions are pinned in Git (`targetRevision`) and updates go through CODEOWNERS PR review, but chart content is not signature-verified against the registry. See §7. | Base |

### TB-08 · Git → ArgoCD (GitOps delivery)

| ID | Element | STRIDE | Threat | L | I | Disposition | Control / Reference | Edition |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| TM-24 | GitHub App key | S | Attacker obtains the GitHub App private key and clones ArgoCD's repository read access. | 1 | 2 | Mitigated | Key stored in hub Key Vault (ADR 0003); Entra-authenticated access only; every SecretGet is logged to the persistent Log Analytics workspace. | Base |
| TM-25 | GitOps manifest | T | Malicious GitOps manifest merged to `gitops/` deploys an unauthorised workload or escalates cluster permissions. | 1 | 3 | Mitigated | CODEOWNERS on `gitops/`; PR review required on `main` (see [PR review policy](11-security.md#pr-review-policy)); ArgoCD AppProject restricts destination namespaces and repos; `kyverno test` in CI ([08-deployment-workflow.md](08-deployment-workflow.md)). | Base |
| TM-26 | AppProject | E | ArgoCD AppProject escape — Application targeting an unauthorised cluster or namespace. | 1 | 3 | Mitigated | AppProject `destinations` restricts server + namespace; ArgoCD workload identity holds RBAC Cluster Admin only on the named spoke cluster resource ([08-deployment-workflow.md](08-deployment-workflow.md)). | Base |

### TB-09 · Engineer → Control plane

| ID | Element | STRIDE | Threat | L | I | Disposition | Control / Reference | Edition |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| TM-27 | Entra credentials | S | Attacker obtains engineer credentials and signs in to the Azure control plane or AKS API. | 1 | 3 | Mitigated | MFA required via Conditional Access; PIM activation requires a second approval identity; break-glass sign-in triggers a Log Analytics alert ([11-security.md](11-security.md) identity layer). | Base |
| TM-28 | Break-glass account | S | Break-glass account abused for unauthorised admin access. | 1 | 3 | Accepted risk | Break-glass accounts hold permanent Global Administrator and Owner roles by design; excluded from Conditional Access; monitored by a Log Analytics security alert. Accepted risk: [11-security.md](11-security.md) accepted risks — "Break-glass accounts excluded from Conditional Access". | Base |
| TM-29 | ARM / AKS API | T | Engineer makes an unauthorised infrastructure change outside the CI workflow. | 1 | 3 | Mitigated | PIM time-limited role (approved activation required); every ARM write is in the Activity Log (persistent workspace); `block-prod.sh` blocks all prod commands from Claude Code ([06-deployment-control.md](06-deployment-control.md)). | Base |
| TM-30 | Activity Log | R | Admin action performed without an audit trail — engineer denies making a change. | 1 | 2 | Mitigated | Activity Log + Entra sign-in log in persistent Log Analytics workspace (13-month retention, NFR-07); PIM activation log preserved. | Base |

### TB-10 · CI/CD → Terraform state

| ID | Element | STRIDE | Threat | L | I | Disposition | Control / Reference | Edition |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| TM-31 | State account | S | Attacker gains read access to the state storage account to enumerate resource topology. | 1 | 2 | Mitigated | Entra-only authentication (shared key access disabled); named identities only; delete lock; policy exemption for GitHub-hosted runners is scoped and expiring ([11-security.md](11-security.md) phase 1 state hardening). | Base |
| TM-32 | State file | T | State file corrupted or poisoned to cause a destructive plan on next apply. | 1 | 3 | Mitigated | Blob versioning (30-day soft delete) allows rollback; Terraform state locking prevents concurrent writes; every apply re-reads and validates state. | Base |
| TM-33 | State content | I | State file exposes resource IDs and RBAC assignment IDs used for reconnaissance. | 1 | 1 | Accepted risk | State contains no plaintext secrets by design (ADR 0003, ADR 0007); resource IDs are not classified as secret; Entra auth + named identities is the control. Accepted risk: [11-security.md](11-security.md) "Public endpoint on the Terraform state account". | Base |

### TB-11 · Management cluster ↔ Workload clusters

| ID | Element | STRIDE | Threat | L | I | Disposition | Control / Reference | Edition |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| TM-34 | ArgoCD Application | S | Rogue ArgoCD Application targeting an unauthorised cluster or namespace. | 1 | 3 | Mitigated | AppProject destination restrictions; ArgoCD Entra SSO with no local admin; Kyverno namespace label enforcement blocks unlabelled namespaces ([08-deployment-workflow.md](08-deployment-workflow.md)). | Base |
| TM-35 | Telemetry flow | I | Telemetry (metrics labels, log lines, trace spans) carries request paths or identifiers that constitute personal data. | 2 | 2 | Accepted risk | Telemetry is aggregated; telemetry data minimization is not designed yet. Data-minimization review is a future operational item. Accepted risk — added to [11-security.md](11-security.md) accepted risks. | Base |
| TM-36 | ArgoCD RBAC Cluster Admin | E | ArgoCD's RBAC Cluster Admin role used beyond its intended reconciliation purpose. | 1 | 3 | Mitigated | Role scoped to the spoke cluster resource only (not subscription or management group); assignment is in the `argocd-registration` module and reviewed on every apply ([08-deployment-workflow.md](08-deployment-workflow.md)). | Base |

### TB-12 · On-premises → Hub (Enterprise Edition only)

| ID | Element | STRIDE | Threat | L | I | Disposition | Control / Reference | Edition |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| TM-37 | VPN — compromised on-prem host | S | A compromised on-premises host holds a valid VPN credential and reaches hub resources over the IPsec tunnel. | 1 | 3 | Not applicable (Base — no VPN path exists); Mitigated (EE) | EE: NSG rules and Azure Firewall restrict on-prem-sourced traffic to specific private endpoint subnets only; IKEv2 certificate auth per site limits credential blast radius; each site's credential is distinct. Base: no on-premises path exists (CON-06). | EE |
| TM-38 | On-prem pull job | T | On-premises backup pull job writes beyond its read-only scope to modify Azure data. | 1 | 3 | Mitigated (EE) | Pull jobs use read-only Entra identities scoped to specific containers; NSG rules restrict VPN-sourced traffic to those private endpoint subnets only; push from Azure is rejected ([13-storage-backup-dr.md](13-storage-backup-dr.md)). | EE |
| TM-39 | IPsec tunnel | I | VPN tunnel traffic intercepted in transit between on-prem and Azure. | 1 | 3 | Mitigated (EE) | IPsec with IKEv2 provides encryption in transit; verify: AES-256 is the default cipher suite for Azure VPN Gateway. | EE |

### TB-13 · Cluster egress → Internet

| ID | Element | STRIDE | Threat | L | I | Disposition | Control / Reference | Edition |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| TM-40 | Pod egress | T | Compromised pod exfiltrates data to an attacker C2 server over outbound HTTP/S. | 2 | 3 | Accepted risk (Base); Mitigated (EE) | Base: default-deny NetworkPolicy limits which pods reach egress; NAT Gateway provides a fixed egress IP. No FQDN filtering. EE: Azure Firewall application rules. Accepted risk (Base): [11-security.md](11-security.md) "Egress filtering, WAF and origin lock". | Base / EE |
| TM-41 | Pod egress | D | Compromised pod used for outbound DDoS or crypto mining, depleting node and network resources. | 1 | 2 | Mitigated | Resource limits on every pod required by Kyverno; Defender for Containers runtime sensor detects anomalous outbound (live sessions) ([11-security.md](11-security.md) runtime detection). | Base |

### TB-14 · Backup and recovery data

| ID | Element | STRIDE | Threat | L | I | Disposition | Control / Reference | Edition |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| TM-42 | — | — | *Merged into TM-13.* Duplicate threat and identical controls; TM-13 is the canonical entry. ID retained for traceability. | — | — | — | — | — |
| TM-43 | Backup storage | I | Backup data accessed by an unauthorised identity. | 1 | 3 | Mitigated | Entra-only authentication on storage accounts; on-prem pull jobs use read-only named identities scoped to specific containers; no anonymous access; Key Vault and storage diagnostic logs in persistent workspace ([13-storage-backup-dr.md](13-storage-backup-dr.md)). | Base |
| TM-44 | Restore integrity | D | Restore fails because backup data is corrupted or incomplete. | 1 | 3 | Mitigated by design; evidence: restore test session (phase 6, not yet run) | Multiple restore paths (PITR, Blob versioning, Azure Backup) provide redundancy; ZRS replication keeps three zone copies of prod media, and RA-GZRS adds the geo-redundant copy in Enterprise Edition; restore tests are a phase 6 acceptance criterion and have not yet been run ([13-storage-backup-dr.md](13-storage-backup-dr.md)). | Base |

### TB-15 · Engineering tooling → Platform

| ID | Element | STRIDE | Threat | L | I | Disposition | Control / Reference | Edition |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| TM-45 | Claude Code — Azure | S | Prompt injection via repo content causes Claude Code to take actions as though authorized by the engineer for Azure resources. | 2 | 2 | Mitigated | `sp-claude-reader` is Reader-only in Azure (no write operations); `block-prod.sh` blocks all prod commands; Claude Code's Azure actions are bounded by the read-only identity ([18-claude-code-setup.md](18-claude-code-setup.md)). | Base |
| TM-46 | Claude Code — GitHub | T | Prompt injection causes Claude Code to open a branch and PR containing malicious Terraform or policy changes. | 2 | 3 | Mitigated | CODEOWNERS on `terraform/`, `gitops/`, `policy/`, `.github/` name the engineer, who is the only one who merges, after required status checks and a self-review (see [PR review policy](11-security.md#pr-review-policy)); a second required reviewer applies at two engineers; `terraform test`, Conftest and tflint run in CI and must pass; a PR is not a deployment ([11-security.md](11-security.md) phase 1 GitHub hardening). | Base |
| TM-47 | Azure DevOps MCP | T | Azure DevOps MCP writes false or misleading work items to the backlog, corrupting the delivery record. | 1 | 1 | Accepted risk (L1/I1) | Work items have no impact on the security boundary; a false entry can be corrected by an engineer and leaves no persistent harm. Accepted risk: [11-security.md](11-security.md) accepted risks — "No approval gate on Azure DevOps MCP work-item writes". | Base |

---

## 7. Gaps

Each gap has no existing control in the design. Gaps requiring a phase 2 or later control are candidates for the delivery plan; none are added without engineer approval.

| Gap | Threat IDs | Description | Proposed remedy | Phase / decision |
| --- | --- | --- | --- | --- |
| Saleor dashboard internet exposure | TM-48 | Dashboard login page is reachable from the internet with no IP restriction or additional authentication beyond the Saleor application login; shop staff is a privileged application-layer role (orders and catalog), making phishing a meaningful attack path | Deploy dashboard on an internal-only HTTPRoute reachable via Bastion / VPN (decided over an IP allow-list — the route-based control does not depend on a maintained IP list); implement when the dashboard chart is finalised | Phase 4 |
| In-cluster Redis without authentication or TLS | TM-50 | In-cluster Redis has no authentication or TLS in Base Edition; any pod with an explicit NetworkPolicy allow rule can read or write Redis data, including session tokens and cached customer data | Mount a Redis AUTH password from Key Vault via the Secrets Store CSI driver; configure TLS between pods and Redis; implement in phase 4 when in-cluster Redis is deployed | Phase 4 |
| Upstream Helm chart integrity | TM-52 | Helm chart versions are pinned in Git and updates go through CODEOWNERS PR review, but chart content is not signature-verified; a compromised chart registry could serve a malicious chart at the same pinned version | Pin each platform add-on chart by OCI digest and mirror to ACR with the same `oras cp` pattern as container images (ADR 0006); update `gitops/images.lock` to include chart digests; ArgoCD sources charts from ACR OCI URL | Phase 3 |

---

## 8. Creation-time findings

One creation-time finding emerged from the threat model: **encryption at host on AKS node pools** is a creation-time-fixed setting (node pool recreate required to change). It was an accepted risk in [11-security.md](11-security.md); ADR 0015 (Accepted 2026-12-09) enables it in the Base Edition AKS module from the first cluster.

**Finding:** AKS `enableEncryptionAtHost` must be set to `true` on every node pool before the cluster is created. If the cluster is built without it, enabling it later requires recreating each node pool, causing workload disruption.

**Decision:** ADR 0015 (Accepted 2026-12-09) — enable from day one; add `EncryptionAtHost` subscription feature registration to `terraform/bootstrap/`; verify VM size support (`Standard_D2as_v5`, `Standard_D4as_v5`) before the phase 3 apply; confirm cost (expected negligible). See [ADR 0015](../adr/0015-aks-encryption-at-host.md).

**Creation-time register:** row added to [enterprise-components.md](enterprise-components.md) under AKS (Networking and identity section).

**11-security.md:** the "Encryption at host for AKS nodes" accepted-risk row is updated to reference ADR 0015 as the resolution; ADR 0015 is accepted; the row stays in the table, marked resolved, until the AKS module applies the change in phase 3.

---

## 9. Review record

This model is reviewed at every phase release and whenever an ADR changes a trust boundary. The reviewer records the date and any new TM-IDs or changed dispositions. The reviewer also updates the rows in `security-controls.md` for controls built or deferred in the phase.

| Date | Reviewer | Notes |
| --- | --- | --- |
| 2026-12-09 | Mahmood Rajput | Initial version. 47 threats across 15 trust boundaries. 4 gaps; 1 creation-time finding (ADR 0015 Proposed). |
| 2026-12-09 | Mahmood Rajput | Revision 1. 52 entries (51 active threats + TM-42 merged into TM-13); 5 new IDs (TM-48–TM-52). 3 gaps (TM-48, TM-50, TM-52). OR-04 removed from header (trace fails); doc inconsistency note deleted (08-deployment-workflow.md fixed to GitHub App only); TM-04 split (bot traffic accepted risk; dashboard exposure TM-48 Gap); TM-12/TM-40 changed from Gap to Accepted risk; TM-37 reframed (compromised on-prem host, EE mitigated by NSG/Firewall); TM-44 disposition updated (evidence pending phase 6); TM-47 changed to Accepted risk; ADR 0015 CR-04 removed, cost updated. |
| 2026-12-09 | Mahmood Rajput | ADR 0015 accepted: encryption at host enabled on every node pool from phase 3; creation-time finding resolved. No other changes. |
| 2026-12-22 | Mahmood Rajput | Phase 1a release review (`v0.1.0-a`), recorded in [`2026-12-phase-1a-step-back.md`](../review/2026-12-phase-1a-step-back.md). No new TM-IDs. TM-16 and TM-46 reworded to match the PR review policy (checks plus self-review, not a required second reviewer). TM-16 notes the `release-please` write path. Open: state container soft delete (F2). F4 (release PR checks) fixed by reusing the Renovate PAT; scope to verify. |

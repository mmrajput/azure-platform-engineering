# Enterprise Edition Components

*Owner: Mahmood Rajput · Status: planned · ADRs: [0001](../adr/0001-base-and-enterprise-editions.md) · Requirements: FR-11, FR-13*

Each component is self-contained: nothing in Base Edition assumes it is present. Components plug into seams that already exist in every Base Edition module; adding one is an ADR, not a configuration flip. See [ADR 0001](../adr/0001-base-and-enterprise-editions.md) for the design decision, [01-overview.md](01-overview.md) for the catalog, and [07-testing.md](07-testing.md) for the seam tests.

---

## How every component is added

1. Write an ADR (status `Proposed`; engineer accepts it).
2. Write the Terraform module under `terraform/modules/<name>/` with its `tests/` folder.
3. Add a stack folder under `terraform/live/<env>/<name>/` with its `env.hcl` lines.
4. Update CI and policy if the component needs new guards.
5. Apply through the normal deployment workflow. One PR per stack.

The component is never back-ported to change Base Edition modules, only to add inputs that already exist as seams (empty or null by default).

---

## Azure Firewall (hub)

**Requirement trigger:** an audit or security policy that requires all east-west and outbound traffic to pass through a stateful L7 firewall with FQDN filtering.

**Tree location:**
```
terraform/
  modules/firewall/
  live/hub/firewall/
```

**Module interface (seam already in `modules/network`):**

| Input | Base Edition value | Enterprise Edition value |
| --- | --- | --- |
| `outbound_type` | `"userAssignedNATGateway"` | `"userDefinedRouting"` |
| `firewall_private_ip` | `null` | `<firewall private IP>` |

**Plug-in effects:**

- `AzureFirewallSubnet` and `AzureFirewallManagementSubnet` are reserved in every Base Edition hub VNet at no cost (see [Networking](03-networking.md)). The Firewall stack simply deploys into them.
- AKS `outbound_type` is changed **in place** via `az aks update --outbound-type userDefinedRouting` on a BYO VNet cluster. Expect brief connection disruption and a new egress IP; update any system that allowlists the egress IP. See register row 4 and ADR 0001 spike 1.
- UDR is added to each spoke subnet, pointing `0.0.0.0/0` at the firewall's private IP.

**`env.hcl` changes:**
```hcl
stacks  = [..., "firewall"]
settings = {
  network = {
    outbound_type       = "userDefinedRouting"
    firewall_private_ip = dependency.firewall.outputs.private_ip
  }
}
```

**Policies:** Azure Policy `require-azurefirewall-threat-intelligence` assigned at hub scope.

**Cost (West Europe, pay-as-you-go):** Azure Firewall Premium ~€2.60/hour running; ~€1.00/hour stopped. See [Cost Estimate](14-cost-estimate.md).

**Seam tests:** `terraform/modules/network/tests/seam_firewall.tftest.hcl` — plan with `outbound_type = "userDefinedRouting"` and a non-null `firewall_private_ip`; asserts UDR and subnet delegation are valid.

---

## VPN Gateway (hub)

**Requirement trigger:** on-premises sites need private connectivity to the Azure hub without using ExpressRoute.

**Tree location:**
```
terraform/
  modules/vpn-gateway/
  live/hub/vpn-gateway/
```

**Module interface (seam already in `modules/network`):**

| Input | Base Edition value | Enterprise Edition value |
| --- | --- | --- |
| `gateway_subnet_prefix` | reserved in CIDR plan | populated from `env.hcl.settings.network` |
| `use_remote_gateways` | `false` (spoke peering) | `true` |

**Plug-in effects:**

- `GatewaySubnet` is reserved in every Base Edition hub VNet. The VPN Gateway stack deploys into it.
- Spoke peering gains `use_remote_gateways = true` on the next apply; no AKS rebuild required.

**`env.hcl` changes:**
```hcl
stacks  = [..., "vpn-gateway"]
settings = {
  network = {
    use_remote_gateways = true
  }
}
```

**Cost (West Europe, pay-as-you-go):** VpnGw2 ~€0.46/hour; S2S connections €0.013/hour each. See [Cost Estimate](14-cost-estimate.md).

**Seam tests:** `terraform/modules/network/tests/seam_vpn.tftest.hcl` — plan with `use_remote_gateways = true`; asserts peering flags are valid.

---

## DNS Private Resolver (hub)

**Requirement trigger:** on-premises clients must resolve Azure private DNS zones (`.privatelink.*`), or Azure resources must resolve on-premises hostnames.

**Tree location:**
```
terraform/
  modules/dns-resolver/
  live/hub/dns-resolver/
```

**Module interface (seam already in `modules/network`):**

| Input | Base Edition value | Enterprise Edition value |
| --- | --- | --- |
| `resolver_inbound_subnet_prefix` | reserved in CIDR plan | populated from `env.hcl.settings.network` |
| `resolver_outbound_subnet_prefix` | reserved in CIDR plan | populated from `env.hcl.settings.network` |

**Plug-in effects:**

- `snet-resolver-inbound` and `snet-resolver-outbound` are reserved in every Base Edition hub VNet.
- Conditional forwarders on on-premises DNS servers point to the resolver's inbound IP.
- Outbound endpoints reach on-premises resolvers for `.corp` domains.

**Cost (West Europe, pay-as-you-go):** ~€0.07/hour for one inbound + one outbound endpoint. See [Cost Estimate](14-cost-estimate.md).

**Seam tests:** `terraform/modules/network/tests/seam_resolver.tftest.hcl` — plan with non-null resolver subnet prefixes; asserts subnet delegation is valid.

---

## VNet Flow Logs with Traffic Analytics (hub)

**Requirement trigger:** a network audit or security policy requires visibility into accepted and denied traffic flows across all VNets, with anomaly detection via Traffic Analytics.

**Tree location:**
```
terraform/
  modules/network/   # flow_log variable added to existing module; no separate module needed
```

**Module interface (seam already in `modules/network`):**

| Input | Base Edition value | Enterprise Edition value |
| --- | --- | --- |
| `flow_log` | `null` | `{ workspace_id = <log analytics resource ID>, storage_account_id = <storage resource ID>, enabled = true, retention_days = 30 }` |

**Plug-in effects:**

- An `azurerm_network_watcher_flow_log` resource is created for each VNet's NSG when `flow_log` is non-null. No VNet or NSG rebuild required.
- Traffic Analytics processes raw flow logs via the existing Log Analytics workspace in `rg-hub-monitoring`.

**`env.hcl` changes:**
```hcl
settings = {
  network = {
    flow_log = {
      workspace_id       = dependency.monitoring.outputs.log_analytics_workspace_id
      storage_account_id = dependency.monitoring.outputs.diagnostics_storage_account_id
      enabled            = true
      retention_days     = 30
    }
  }
}
```

**Cost (West Europe, pay-as-you-go):** ~€0.07/GB of flow log data processed by Traffic Analytics; storage for raw logs at Blob LRS rates. At Base Edition traffic volumes, typically <€5/month. See [Cost Estimate](14-cost-estimate.md).

**Seam tests:** `terraform/modules/network/tests/seam_flow_log.tftest.hcl` — plan with non-null `flow_log`; asserts `azurerm_network_watcher_flow_log` resources are created for each NSG. Written in phase 1b with the network module.

---

## DDoS Network Protection (subscription)

**Requirement trigger:** a customer's compliance framework requires DDoS Network Protection on all public IP addresses, or the platform hosts high-value public endpoints that justify the cost.

**Tree location:**
```
terraform/
  modules/ddos/
  live/hub/ddos/
```

**Module interface (seam already in `modules/network`):**

| Input | Base Edition value | Enterprise Edition value |
| --- | --- | --- |
| `ddos_protection_plan_id` | `null` | `<plan resource ID>` |

**Plug-in effects:**

- VNets are associated with the DDoS plan on the next apply; no rebuild required.
- DDoS metrics flow to the existing Log Analytics workspace.

**`env.hcl` changes:**
```hcl
stacks  = [..., "ddos"]
settings = {
  network = {
    ddos_protection_plan_id = dependency.ddos.outputs.plan_id
  }
}
```

**Cost (West Europe, pay-as-you-go):** ~€2,944/month (plan) + €29/month per protected public IP. This is the most expensive single component. See [Cost Estimate](14-cost-estimate.md).

**Seam tests:** `terraform/modules/network/tests/seam_ddos.tftest.hcl` — plan with a non-null `ddos_protection_plan_id`; asserts VNet association is valid.

---

## Front Door Premium + WAF (global)

**Requirement trigger:** the workload needs a global CDN with WAF and bot-protection in front of Application Gateway for Containers, or multi-region routing.

**Tree location:**
```
terraform/
  modules/frontdoor/
  live/hub/frontdoor/
```

**Module interface (seam already in `modules/ingress`):**

| Input | Base Edition value | Enterprise Edition value |
| --- | --- | --- |
| `origin_lock_header` | `""` (no lock) | `<Front Door ID>` for `X-Azure-FDID` ACL |
| `origin_lock_service_tag` | `""` | `"AzureFrontDoor.Backend"` for NSG rule |

**Plug-in effects:**

- AGC's NSG rule and header ACL are populated from Front Door's output on the next apply; no AKS rebuild.
- TLS terminates at Front Door; AGC receives HTTPS from Front Door's origin pool.

**Cost (West Europe, pay-as-you-go):** Front Door Premium ~€0.012/GB data transfer + ~€0.17/hour base; WAF included. See [Cost Estimate](14-cost-estimate.md).

**Seam tests:** `terraform/modules/ingress/tests/seam_frontdoor.tftest.hcl` — plan with non-empty `origin_lock_header`; asserts NSG rule and ACL entries are valid.

---

## Azure Managed Redis Enterprise (dev / prod)

**Requirement trigger:** Redis cache workloads require Active-Active geo-replication, sub-millisecond latency at scale, or compliance controls that prohibit in-cluster Redis.

**Tree location:**
```
terraform/
  modules/managed-redis/
  live/dev/managed-redis/
  live/prod/managed-redis/
```

**Module interface (the module `modules/managed-redis` is built for this component; in Base Edition the seam is the `edition` label on the cluster secret, which selects the Redis settings in the Helm values, see [Deployment Workflow](08-deployment-workflow.md)):**

| Input | Base Edition value | Enterprise Edition value |
| --- | --- | --- |
| `redis_host` | in-cluster Redis service DNS | Managed Redis private endpoint FQDN |
| `redis_port` | `6379` | `10000` (Managed Redis TLS port) |

**Plug-in effects:**

- A cluster secret is updated with the new `redis_host` and `redis_port`; Saleor's Helm values pick them up on the next ArgoCD sync. See [Deployment Workflow](08-deployment-workflow.md).
- In-cluster Redis deployment is scaled to zero (Helm value `redis.enabled = false`).

**Cost (West Europe, pay-as-you-go):** Azure Managed Redis Enterprise E10 ~€2.00/hour running. See [Cost Estimate](14-cost-estimate.md).

**Seam tests:** `terraform/modules/managed-redis/tests/seam_managed_redis.tftest.hcl` — plan with non-null `redis_host`; asserts private endpoint and Key Vault secret are valid.

---

## Microsoft Sentinel (hub)

**Requirement trigger:** a SOC team needs SIEM/SOAR on top of the existing Log Analytics workspace, or a compliance framework requires centralized security event management.

**Tree location:**
```
terraform/
  modules/sentinel/
  live/hub/sentinel/
```

**Plug-in effects:**

- Sentinel is enabled on the existing `log-hub-platform` Log Analytics workspace (no new workspace needed).
- Existing Defender for Cloud, Entra ID, and Activity Log connectors are activated.
- Analytics rules, automation rules, and watchlists are deployed as Terraform resources.

**Cost (West Europe, pay-as-you-go):** pay-per-GB ingestion above 10 GB/day free tier; ~€2.46/GB thereafter at this log volume. See [Cost Estimate](14-cost-estimate.md).

**Seam tests:** `terraform/modules/sentinel/tests/unit.tftest.hcl` — plan; asserts workspace enablement and connector resources are valid.

---

## Regional DR (hub-dr / prod-dr)

**Requirement trigger:** the platform must meet an RTO/RPO SLA that requires a warm standby in a second Azure region, or a customer's business continuity policy requires geo-redundant infrastructure.

**Tree location:**
```
terraform/
  live/hub-dr/     # paired region hub (North Europe)
  live/prod-dr/    # paired region prod spoke
```

**Plug-in effects:**

- A second hub VNet is deployed in the paired region (North Europe). Its layout mirrors the primary hub.
- Prod spoke is peered to the DR hub.
- PostgreSQL geo-redundant backup is already on in Base Edition prod ([ADR 0021](../adr/0021-prod-postgresql-general-purpose.md)), so this prerequisite is met; it is fixed at creation, so it cannot be added to a server that was built without it.
- Traffic Manager or Front Door (if already deployed) routes failover traffic.

**`env.hcl` for hub-dr:**
```hcl
locals {
  env             = "hub-dr"
  edition         = "enterprise"
  location        = "northeurope"
  prevent_destroy = false
  state_account   = get_env("ARM_STATE_ACCOUNT_HUBDR")
  state_container = "tfstate-hub-dr"
  subscription_id = get_env("ARM_SUBSCRIPTION_ID_HUB")  # or separate DR subscription
  stacks          = ["resource-groups", "network", "acr", "monitoring"]
  settings        = {}
}
```

**Cost (West Europe + North Europe, pay-as-you-go):** duplicates hub and prod networking and compute costs in the paired region. See [Cost Estimate](14-cost-estimate.md).

**Seam tests:** seam tests in `modules/network` already validate multi-region inputs. DR-specific integration tests live in the `hub-dr` stack folder.

---

## QA Environment

**Requirement trigger:** a customer's release process requires a dedicated QA environment that mirrors production sizing, with separate approval gates and separate state.

**Tree location:**
```
terraform/
  live/qa/
```

**Plug-in effects:**

- A new `qa/` environment folder is added under `terraform/live/`. Its `env.hcl.stacks` mirrors prod; its `env.hcl.settings` uses prod-equivalent sizing.
- A separate GitHub Actions environment `qa` is created with its own OIDC identity and required reviewers.
- State is stored in `tfstate-qa` (a new container in `sttfstatep6k1gb`).

**`env.hcl` for QA:**
```hcl
locals {
  env             = "qa"
  edition         = "enterprise"
  location        = "westeurope"
  prevent_destroy = false
  state_account   = get_env("ARM_STATE_ACCOUNT_QA")
  state_container = "tfstate-qa"
  subscription_id = get_env("ARM_SUBSCRIPTION_ID_QA")
  stacks          = ["resource-groups", "network", "aks", "postgres", "keyvault", "acr", "storage"]
  settings = {
    aks      = { sku_tier = "Standard", zones = [1, 2, 3] }
    postgres = { sku = "GP_Standard_D4ds_v5", ha_mode = "ZoneRedundant" }
  }
}
```

**Cost:** mirrors prod spoke cost (~€6–9/hour running). See [Cost Estimate](14-cost-estimate.md).

---

## Search Engine (dev / prod)

**Requirement trigger:** full-text catalog search response times or relevance quality have degraded under load, or PostgreSQL FTS becomes a bottleneck at [NFR-04](00-requirements.md) load targets or beyond.

At Base Edition load levels PostgreSQL full-text search is adequate. At NFR-04 sustained catalog load (500 req/s), FTS on a GP D4ds server becomes the dominant CPU consumer for search queries; at NFR-04 peak (2,500–5,000 req/s catalog) it is a hard ceiling.

**Options:**

| Option | Pros | Cons |
| --- | --- | --- |
| **Meilisearch on AKS** (recommended) | Open-source, fast relevance, runs in-cluster with no extra Azure service | Requires Saleor plugin (`meilisearch` extra), AKS PVC for index storage, operational toil for upgrades |
| Azure AI Search | Managed, HA, integrates with Azure Monitor | Highest cost; overkill at NFR-04 for catalog search alone |
| OpenSearch on AKS | Mature, Saleor has an OpenSearch plugin | Higher memory footprint than Meilisearch; more complex ops |

**Tree location:**
```
terraform/
  modules/search/        # Kubernetes Deployment + PVC; no Azure resource in Base Edition path
  live/prod/search/
```

**Module interface (`modules/search` is built for this component; in Base Edition the seam is in the Saleor Helm values, not in a Terraform module):**

| Input | Base Edition value | Enterprise Edition value |
| --- | --- | --- |
| `search_endpoint` | `null` (Saleor uses PostgreSQL FTS) | `http://meilisearch.search.svc:7700` or Azure AI Search endpoint |
| `search_api_key` | `null` | Key Vault secret reference |

The seam ensures the Saleor Helm values can switch from FTS to an external search engine without an AKS rebuild or PostgreSQL change. `search_endpoint = null` means no external search; Saleor falls back to its built-in FTS path.

**`env.hcl` changes:**
```hcl
stacks  = [..., "search"]
settings = {
  workload = {
    search_endpoint = "http://meilisearch.search.svc:7700"
  }
}
```

**Cost (Meilisearch on AKS, West Europe, pay-as-you-go):** one additional spot node or a Deployment on existing headroom. A D2ds_v5 node (~€0.08/hour spot) is sufficient at NFR-04. PVC storage at Premium SSD P10 rates (~€4.60/month per 32 GiB). Azure AI Search Standard S1: ~€210/month. See [Cost Estimate](14-cost-estimate.md).

**Seam tests:** `terraform/modules/search/tests/seam_search.tftest.hcl` — plan with a non-null `search_endpoint`; asserts the secret reference and ConfigMap are valid.

---

## Data Platform (Fabric + Purview)

**Requirement trigger:** analytics must not query the production database, and reports need a near-real-time copy of shop data in a governed lakehouse.

Full design, decisions, and cost breakdown: [Data Platform](15-data-platform.md).

**Tree location:**
```
terraform/
  modules/data-platform/
  live/data/
```

**Module interface (seam already in `modules/postgres`):**

| Input | Base Edition value | Enterprise Edition value |
| --- | --- | --- |
| `postgres_tier` | `"Burstable"` in dev, `"GeneralPurpose"` in prod | `"GeneralPurpose"` (Fabric mirroring requires GP or Memory Optimized) |
| `postgres_version` | `"16"` | `"17"` (required for automatic HA failover with mirroring) |

**Plug-in effects:**

- Base Edition prod is already General Purpose ([ADR 0021](../adr/0021-prod-postgresql-general-purpose.md)), so mirroring can use it. Dev stays Burstable. Whether Burstable can be changed in place to General Purpose is open until spike SA-02 runs; if it cannot, plan a restore to a new server.
- A `data/` spoke (`10.0.64.0/20`) is peered to the hub. A VNet data gateway runs in a delegated subnet.
- Fabric capacity F2 is provisioned in West Europe. Mirroring is configured via the Fabric REST API.

**`env.hcl` changes:**
```hcl
stacks  = [..., "data-platform"]
settings = {
  postgres = {
    tier    = "GeneralPurpose"
    version = "17"
  }
}
```

**Cost (West Europe, 24/7):** ~€340–410/month in Azure + ~€125/month Power BI Pro. See [Data Platform](15-data-platform.md) for breakdown and [Cost Estimate](14-cost-estimate.md) for the add-on row.

**Seam tests:** `terraform/modules/postgres/tests/seam_data_platform.tftest.hcl` — plan with `tier = "GeneralPurpose"` and `version = "17"`; asserts logical replication parameters and managed identity enablement are valid.

---

## Persistent Management Cluster (hub)

**Requirement trigger:** an on-call team needs ArgoCD, Prometheus, Loki and Tempo dashboards that survive session end, or an enterprise customer's SLA requires a GitOps controller that is always available.

**Relationship to ADR 0011:** [ADR 0011](../adr/0011-hub-rebuilt-per-session.md) locks the management cluster to session-scoped teardown for the Base Edition sandbox (cost reason: ~€0.15/hour node, ~€0.70+/hour at Standard tier with three zones; ~€290+/month persistent). This component overrides that decision for a paying Enterprise Edition customer whose uptime SLA requires it.

**Tree location:**

Move the management cluster stack from session-scoped to persistent:
```
terraform/
  _global/mgmt-cluster/   # moved from hub/mgmt-cluster
```

**Plug-in effects:**

- `prevent_destroy = true` is set on the management cluster stack in `_global/mgmt-cluster/terragrunt.hcl`. The cluster survives `down.sh`; `scripts/check-units.sh` already enforces this.
- The hub runner retains its path to the private AKS API between sessions; ArgoCD continues to reconcile application state.
- Private DNS zone links for the management cluster API remain because `_global/foundation` owns the zone.
- Existing spoke clusters managed by this ArgoCD instance remain managed without a re-registration step.

**`env.hcl` changes (hub):**

No `env.hcl` stacks change is needed. The management cluster leaves the session-scoped `hub/` tree and enters `_global/`. The `up.sh` script skips any stack already in `_global/` (it is persistent by definition).

**Cost (West Europe, pay-as-you-go, 24/7):**

| SKU | Cost |
| --- | --- |
| Standard tier, 1 node (`Standard_D2ds_v5`), single zone (Base Edition-like sizing) | ~€0.11/hour node + ~€0.10/hour SLA uplift ≈ €155/month |
| Standard tier, 3 nodes (`Standard_D2ds_v5`), three zones (Enterprise Edition prod sizing) | ~€0.33/hour nodes + ~€0.10/hour SLA uplift ≈ €310/month |

This cost is in addition to the persistent `_global` layer cost; it does not replace the session-based compute.

**Seam tests:** no new seam test required — the management cluster module is unchanged; only the Terragrunt stack location moves. The delivery plan acceptance criterion for the phase that enables this component is that `scripts/check-units.sh` enforces `prevent_destroy` on `_global/mgmt-cluster`.

---

## Azure Managed Grafana (hub)

**Requirement trigger:** on-call engineers need dashboards that survive the failure of the AKS cluster they monitor, or a compliance policy requires dashboards served from a managed service outside the cluster.

Full design and observability stages: [Observability](12-observability.md).

**Tree location:**
```
terraform/
  modules/managed-grafana/
  live/hub/managed-grafana/
```

**Plug-in effects:**

- Azure Managed Grafana is provisioned in `rg-hub-monitoring`, outside the hub VNet, with a managed private endpoint to Azure Monitor.
- Existing Prometheus data sources in the hub cluster are added as external Grafana data sources.
- The in-cluster Grafana deployment is scaled to zero (Helm value `grafana.enabled = false` in the monitoring stack).

**Cost (West Europe, pay-as-you-go):** Azure Managed Grafana Essential ~€0.055/hour. See [Cost Estimate](14-cost-estimate.md).

**Seam tests:** `terraform/modules/managed-grafana/tests/unit.tftest.hcl` — plan; asserts private endpoint and data source resources are valid.

---

## Automated Remediation

**Requirement trigger:** an on-call team handles enough incidents per month to justify automated first-response, or a customer SLA requires a mean-time-to-restore that human on-call cannot meet consistently.

Full design, safety rules, and prompt-injection controls: [Automated Remediation](16-automated-remediation.md).

**Tree location:**
```
terraform/
  modules/remediation/
  live/hub/remediation/
```

**Plug-in effects:**

- An Alertmanager webhook receiver routes unknown alerts to the remediation agent (HolmesGPT or Claude).
- A scoped managed identity (`id-remediation`) is granted only the named automatic actions: pod restart, scale within limits, Key Vault secret reload.
- An OPA policy sidecar checks every proposed action against the allow-list before execution.

**Cost:** agent compute (AKS pod) + model usage (~€0.50–5 per incident session). See [Automated Remediation](16-automated-remediation.md).

**Seam tests:** `terraform/modules/remediation/tests/unit.tftest.hcl` — plan; asserts identity scope and OPA sidecar configuration are valid.

---

## Azure Arc and Fleet Management

**Requirement trigger:** a customer runs AKS clusters on-premises (AKS Arc) or at edge sites, and needs them managed from the same GitOps repository and policy hierarchy.

**Tree location:**
```
terraform/
  modules/arc-cluster/
  live/hub/arc/
```

**Plug-in effects:**

- On-prem clusters are registered with Azure Arc from the customer's site. The hub's ArgoCD instance is extended as an ApplicationSet that targets both cloud and Arc clusters.
- Azure Policy for Kubernetes (`config-extension`) is deployed to Arc clusters from the hub governance stack.
- Flux CD may replace ArgoCD for Arc clusters if the customer's GitOps tooling differs.

**Cost:** Azure Arc-enabled Kubernetes: €0.051/vCore/hour for each Arc cluster. See [Cost Estimate](14-cost-estimate.md).

---

## Air-gapped Delivery

**Requirement trigger:** a customer's site has no internet access (regulated, defense, or factory floor), and all container images and Helm charts must be delivered from an offline bundle.

**Plug-in effects:**

- The ACR mirror job (Base Edition: images only) is extended to include Helm charts via ORAS.
- A `scripts/bundle/` folder produces a self-contained install tarball: mirrored images + charts + Terraform modules + `terraform/bootstrap/`.
- An `air-gap.md` runbook documents the disconnected install procedure.

**Cost:** storage for the bundle (~€0.02/GB/month). Engineer time to verify the bundle dominates.

---

## GPU Node Pool

**Requirement trigger:** the workload needs to serve AI/ML models on GPU hardware, and GPU capacity must be shared across workloads and cost-controlled.

**Tree location:**
```
terraform/
  modules/gpu-nodepool/
  live/dev/gpu-nodepool/
  live/prod/gpu-nodepool/
```

**Plug-in effects:**

- A separate node pool tagged `workload=gpu` is added to the existing AKS cluster. Scale-to-zero is configured with KEDA.
- A GPU cost dashboard is added to the monitoring stack.
- Kyverno policy restricts `nvidia.com/gpu` resource requests to pods in the `ml-workloads` namespace.

**Cost (West Europe, pay-as-you-go):** NC4as T4 v3 (1 GPU) ~€0.56/hour when running; €0 when scaled to zero. See [Cost Estimate](14-cost-estimate.md).

---

## Enterprise Edition state playbook

When the first Enterprise Edition component is built, the state layout may need to extend. This section documents the steps.

### Single-subscription setup (Base Edition, unchanged)

All environments share one subscription and one state account (`sttfstatep6k1gb`), with per-environment containers:

| Environment | Container | Pipeline identities |
| --- | --- | --- |
| hub | `tfstate-hub` | `mi-ci-hub` (apply, destroy), `mi-ci-hub-plan` (plan) |
| dev | `tfstate-dev` | `mi-ci-dev` (apply, destroy), `mi-ci-dev-plan` (plan) |
| prod | `tfstate-prod` | `mi-ci-prod` (apply, destroy), `mi-ci-prod-plan` (plan) |

### Per-subscription extension (Enterprise Edition)

When a component requires a separate subscription (QA, DR region, data spoke):

0. **Request vCPU quota in the new subscription** before running any Terraform. Each new subscription starts with low default quota. File a quota increase request via the Azure portal (Subscriptions → Usage + Quotas) for at least `Standard_D*s_v5` (AKS system and user nodes) and `Standard_B*ms` (burstable nodes if still used). Quota increases typically approve within minutes for small requests and up to a business day for larger ones. Do not proceed to step 1 until the quota is confirmed. Add the quota confirmation (ticket number, date) as a comment in the environment's `env.hcl`.

1. Run `terraform/bootstrap/<env>/` (plain Terraform, local state) in the new subscription. This creates the state account or adds a new container to the existing account.
2. Add the per-environment container (`tfstate-qa`, `tfstate-hub-dr`, `tfstate-data`) with its ACL scoped to the new pipeline identity.
3. Add `ARM_SUBSCRIPTION_ID_<ENV>` and `ARM_STATE_ACCOUNT_<ENV>` to the GitHub Actions environment secrets for the new environment.
4. Update `terraform/live/<env>/env.hcl` with `state_account` and `state_container` from the new variables.
5. Apply `_global/foundation` to create the new resource groups and OIDC identity in the new subscription.
6. **Grant cross-subscription RBAC role assignments** (see table below) — these cannot be created by the new environment's pipeline identity itself because it has no rights in the hub subscription yet. Apply them from the hub identity or the engineer's break-glass account.
7. Continue with the component's normal stack applies.

The root `root.hcl` already reads `local.env.state_account` and `local.env.state_container`, so no changes to `root.hcl` are needed. For an environment unit, the move is `env.hcl` values and GitHub Actions secrets, because the `azurerm.hub` provider is already in place (see [Infrastructure as Code](05-iac-terragrunt.md#second-provider-for-hub-resources)). Two things are more than values: `_global/foundation` must be split (see the note below), and an environment that is already running must be rebuilt in the new subscription, or its resources moved. Changing the value does not move them.

**`_global/foundation` in several subscriptions.** `foundation` creates the resource groups and Key Vaults for every environment, and one provider reaches one subscription. The preferred path is one unit per subscription (`foundation-hub`, `foundation-dev`, `foundation-prod`), each with its own state. One unit with several provider aliases is rejected, because all environments would then share one state, and whoever can write it could change every environment's access. This is documentation only; the Base Edition layout does not change.

#### Cross-subscription RBAC role assignments (step 6)

Each new environment's pipeline identity (`mi-ci-<env>`) needs the following roles in the hub subscription before its first stack apply can succeed. These assignments live in `_global/foundation` as `azurerm_role_assignment` resources scoped to the hub subscription resources.

| Role | Scope (hub subscription) | Why needed | Applied by |
| --- | --- | --- | --- |
| **Private DNS Zone Contributor** | Each `privatelink.*` zone in `rg-hub-network` | AKS cluster creation registers its private API endpoint in the hub-owned DNS zone; the cluster identity needs write access to that zone before the cluster is created | Hub pipeline identity (`mi-ci-hub`) or engineer break-glass |
| **Network Contributor** | Hub VNet (`vnet-hub`) | Spoke peering and VNet links for private DNS zones are created by the spoke pipeline identity but target hub resources | Hub pipeline identity or engineer break-glass |
| **Storage Blob Data Contributor** | Terraform state account (`sttfstatep6k1gb`) in `rg-hub-state` | In a single-state-account layout the new environment reads and writes its state container in the hub account | Hub pipeline identity or engineer break-glass |
| **AcrPull** | ACR in `rg-hub-acr` | The new environment's AKS cluster pulls images from the hub ACR; the cluster's kubelet identity needs pull rights | Hub pipeline identity or engineer break-glass |

These assignments are idempotent: they can be applied before the new environment's subscription exists by targeting the hub subscription's resource IDs directly. Add them to `_global/foundation/main.tf` as conditional `azurerm_role_assignment` resources, one block per environment, so they are part of the normal `_global/foundation` apply.

---

## Creation-time decision register

Every architectural choice that is fixed at resource creation time, or whose change later is expensive. Base Edition picks the Enterprise Edition-compatible option wherever that option costs nothing. Rows marked 🚩 are conscious departures with a Fix note.

**Open items:** the in-place change from Burstable to General Purpose remains `unclear` pending spike SA-02 (spike 2 from ADR 0001). Row 10 is marked `unclear`; do not act on its "Change later" column before the spike runs. Zone-redundant HA on an existing General Purpose server is documented by Microsoft as possible, and Base Edition prod starts on General Purpose with HA ([ADR 0021](../adr/0021-prod-postgresql-general-purpose.md)).

### Networking and identity

| Decision | Base Edition choice | Enterprise Edition need | Change later | Compatible? | Verified | Source |
| --- | --- | --- | --- | --- | --- | --- |
| Hub/spoke CIDR plan and subnet reservations (incl. `AzureFirewallSubnet`, `GatewaySubnet`, `snet-resolver-inbound`, `snet-resolver-outbound`) | 10.x hub + per-env /16 spokes with all four reservations in place | Firewall, VPN, DNS Resolver attach to their named subnets | rebuild only when an occupied subnet must be resized; extending address space or adding empty subnets is in-place | ✅ yes — reservations are in the plan today | settled (reasoning): rebuild applies only when an occupied subnet must be resized; for pre-planned, empty-at-creation reservations, in-place subnet addition and address-space extension suffice. | https://learn.microsoft.com/en-us/azure/virtual-network/manage-virtual-network |
| AKS network plugin and dataplane | Azure CNI Overlay with Cilium (Managed) | Same | rebuild (dataplane change) | ✅ yes | verified: 2026-12-07 — in-place migration to CNI Overlay is supported (triggers node reimage); migration is one-way. Since both editions use CNI Overlay, no change is needed. | https://learn.microsoft.com/en-us/azure/aks/update-azure-cni |
| AKS pod CIDR | `172.20.0.0/16` (explicit module value) | Same — `172.20.0.0/16` avoids `10.x` and `192.168.x.x` conflicts; verify customer on-premises plan excludes this range before creating the cluster | rebuild (pod CIDR is set at creation; changing requires a cluster rebuild) | ✅ yes — base edition picks the hybrid-compatible option; Enterprise Edition pre-step: confirm `172.20.0.0/16` is not in the customer's on-premises routing table | settled (ADR 0014, 2026-12-08) — `172.20.0.0/16` is recommended; `192.168.0.0/16` and `10.244.0.0/16` rejected due to common on-prem overlap. | ADR 0014 |
| AKS API access mode | Private cluster with authorized ranges via private endpoint | Same | no change needed — both editions are already private | ✅ yes | settled (reasoning): Base Edition is already private; both editions share the same private access mode. | https://learn.microsoft.com/en-us/answers/questions/2032098/update-existing-public-aks-cluster-to-priavte-aks |
| AKS `outbound_type` | `userAssignedNATGateway` | `userDefinedRouting` via Azure Firewall | in place (`az aks update --outbound-type userDefinedRouting` on a BYO VNet cluster; causes brief connection disruption and a new egress IP) | ✅ yes — in-place change confirmed. **Note:** expect brief connection disruption and a new egress IP; update any system that allowlists the egress IP. | corrected: 2026-12-07 — docs explicitly state "You can now update the outboundType after cluster creation"; spike 1 from ADR 0001 is settled. | https://learn.microsoft.com/en-us/azure/aks/egress-outboundtype |
| AKS `enableEncryptionAtHost` | `true` on every node pool ([ADR 0015](../adr/0015-aks-encryption-at-host.md)) | `true` on every node pool | 🚩 rebuild (node pool recreate — creation-time-fixed per node pool) | 🚩 no (node pool rebuild). **Fix:** enable from day one; see [ADR 0015](../adr/0015-aks-encryption-at-host.md) (Accepted 2026-12-09). Prerequisite: `Microsoft.Compute/EncryptionAtHost` subscription feature registered in `terraform/bootstrap/`; verify VM size support before the phase 3 apply. | decided — ADR 0015 Accepted. | https://learn.microsoft.com/en-us/azure/virtual-machines/disks-enable-host-based-encryption-portal |
| AKS zones | `[1]` dev, `[1,2,3]` prod | `[1,2,3]` all envs | rebuild (node-pool recreate) | ✅ (prod); 🚩 (dev). **Fix:** none — dev intentionally skips zones for cost. | verified: 2026-12-07 — availability zones cannot be changed on an existing node pool; a new node pool must be created and workloads migrated. | https://learn.microsoft.com/en-us/azure/aks/reliability-availability-zones-configure |
| AKS `sku_tier` | `Free` dev, `Standard` prod | `Standard` | in place | ✅ | verified: 2026-12-07 — SKU tier is changeable in-place via `az aks update` with no cluster downtime. | https://learn.microsoft.com/en-us/azure/aks/free-standard-pricing-tiers |
| Identity and RBAC scopes | One managed identity per env, scoped to that env's resource groups | Same, scoped to subscription | in place (scope widening) | ✅ | verified: 2026-12-07 — RBAC role assignments are independent resources; changing scope requires deleting the old assignment and creating a new one. | https://learn.microsoft.com/en-us/azure/role-based-access-control/role-assignments-portal |
| Naming convention | `<name>-<env>-<region>-<n>`, every resource carries `edition` tag | Same | in place | ✅ | settled (reasoning): both editions share the same naming convention; tag updates are in-place. | |

### PostgreSQL

| Decision | Base Edition choice | Enterprise Edition need | Change later | Compatible? | Verified | Source |
| --- | --- | --- | --- | --- | --- | --- |
| PostgreSQL Flexible Server networking mode | Private access (VNet integration, delegated subnet) | Same | rebuild (private vs public cannot be flipped) | ✅ yes | verified: 2026-12-07 — connectivity method is set at creation and cannot be changed; moving in or out of a VNet is not supported in-place. | https://learn.microsoft.com/en-us/answers/questions/5756339/how-to-change-connectivity-method-for-azure-postgr |
| PostgreSQL SKU tier | `Burstable B1ms` in dev; `General Purpose` (`GP_Standard_D2ds_v5`) in prod ([ADR 0021](../adr/0021-prod-postgresql-general-purpose.md)) | `General Purpose` with ZoneRedundant HA in prod | Burstable → General Purpose: unclear (in place with a restart per the scaling documentation, not supported per a Microsoft Q&A answer of January 2026); a restore to a new server (`create_mode = "PointInTimeRestore"`) is the fallback | ✅ for prod, which starts on General Purpose; for dev and a customer who starts on Burstable it awaits spike SA-02. | unclear — in-place tier change (Burstable → General Purpose) is not definitively confirmed; open until SA-02 runs. | https://learn.microsoft.com/en-us/azure/postgresql/compute-storage/concepts-compute |
| PostgreSQL zone-redundant HA | off in dev; on in prod | on | in place on an existing General Purpose server; not available on Burstable | ✅ | verified: 2026-12-31 — zone-redundant HA can be enabled on an existing General Purpose server (Microsoft Learn, high availability concepts). Base Edition prod starts with HA on ([ADR 0021](../adr/0021-prod-postgresql-general-purpose.md)). | https://learn.microsoft.com/en-us/azure/postgresql/high-availability/concepts-high-availability |
| PostgreSQL retention | 7 days dev, 35 days prod (Base Edition) | 35 days in prod | in place (parameter change) | ✅ | verified: 2026-12-07 — backup retention period can be adjusted on an existing server without recreation. | https://learn.microsoft.com/en-us/azure/postgresql/compute-storage/concepts-compute |
| PostgreSQL geo-redundant backup | off in dev; on in prod | on | rebuild (set at creation) | ✅ for prod, which starts with it on. For dev, a rebuild; a Base Edition module test proves `geo_backup = true` plans successfully. | verified: 2026-12-07 — geo-redundant backup is set at creation only; a new server with geo-redundancy and a restore are required. | https://learn.microsoft.com/en-us/answers/questions/5970455/how-to-set-up-a-zrs-grs-bcp-for-azure-postgresql-a |

### Storage, state, subscription layout

| Decision | Base Edition choice | Enterprise Edition need | Change later | Compatible? | Verified | Source |
| --- | --- | --- | --- | --- | --- | --- |
| Subscription layout | Single subscription; per-env resource groups; per-env `ARM_SUBSCRIPTION_ID_HUB`/`_DEV`/`_PROD` variables (same value today) | One subscription per environment under management groups | migration (new values and a state copy per environment; `_global/foundation` is split per subscription; a running environment is rebuilt or its resources moved) | ✅ | verified: 2026-12-07 — moving to per-env subscriptions requires creating new subscriptions, copying Terraform state files, and updating `env.hcl` variable values; no Azure service constraint prevents this. | |
| Terraform state layout | One state account, one container per env (`tfstate-hub`, `tfstate-dev`, `tfstate-prod`); each container ACL scoped to that env's pipeline identity | One state account per env subscription | migration (container copy to new account + `env.hcl` values change) | ✅ | verified: 2026-12-07 — Terraform state is flat files in blob containers; migration is a copy operation and config change with no Azure service rebuild required. | |
| State account hardening | Versioning on, 30-day soft delete, Entra-only auth, delete lock. The public endpoint stays on under a policy exemption with an expiry, because GitHub-hosted runners and the engineer's machine need it ([`bootstrap.md`](bootstrap.md) B8; accepted risk in [`11-security.md`](11-security.md)) | Same, replicated per subscription at bootstrap, plus a private endpoint with public network access disabled; plans and applies run from self-hosted runners (Container Apps jobs in the hub network, registered to the customer's private GitHub repository), and engineers reach state over VPN or a jump host. The Enterprise Edition hub is persistent, so the private endpoint does not conflict with the Base Edition rebuild-per-session model ([ADR 0011](../adr/0011-hub-rebuilt-per-session.md)) | in place (per-sub bootstrap under `terraform/bootstrap/<env>/`) | ✅ | verified: 2026-12-07 — versioning, soft delete, Entra-only auth, private access, and delete locks can all be set or updated on existing storage accounts without recreation. | |
| Prod media blob redundancy | `ZRS` in prod, `LRS` in dev ([ADR 0022](../adr/0022-prod-media-zone-redundant-storage.md)) | `RA-GZRS` + Regional DR origin | in place: ZRS → RA-GZRS is a settings change (portal, PowerShell or CLI) with a one-time egress charge; an account that starts on LRS needs an LRS → ZRS conversion first (no completion SLA, typically starts within 72 hours; wait at least 24 hours before ZRS → GZRS) | ✅ (variable present) | corrected: 2026-12-31 — the Microsoft page (last updated 2026-11-26) lists ZRS → RA-GZRS as a settings change and LRS → ZRS as a conversion; the 2026-12-07 note (LRS → GRS → RA-GZRS) described only the LRS path. | https://learn.microsoft.com/en-us/azure/storage/common/redundancy-migration |
| Management-group hierarchy | Present; Base Edition subscription lives under it | Each env subscription lives under it | migration (subscription move between MGs) | ✅ | verified: 2026-12-07 — moving a subscription between management groups is a supported Azure management operation; no resource data is migrated. | |

### Policy and guards

| Decision | Base Edition choice | Enterprise Edition need | Change later | Compatible? | Verified | Source |
| --- | --- | --- | --- | --- | --- | --- |
| Tag model | `edition = base` on every resource; `env`, `owner`, `cost-center` | `edition = enterprise` on Enterprise Edition stacks only | in place (tag set at stack add) | ✅ | verified: 2026-12-07 — Azure resource tags can be added, updated, or removed on existing resources without recreation. | |
| Budget guard (Azure Policy Deny on named expensive SKUs + €500 alert) | Assigned at Base Edition subscription scope | Removed; replaced by prod-grade `require-*` policies per subscription | in place (policy un-assign + reassign) | ✅ | verified: 2026-12-07 — Azure Policy assignments are independent resources; they can be deleted and recreated at any scope without affecting governed resources. | |
| Prod-grade `require-*` policies | Assigned at prod resource group scope. The PostgreSQL rules have effect **Deny**, because prod PostgreSQL adopts the settings ([ADR 0021](../adr/0021-prod-postgresql-general-purpose.md)); the other rules have effect **Audit** and switch to **Deny** when that environment's `env.hcl.settings` adopt the requirement | Assigned at prod subscription scope | management operation (delete existing assignment, create at broader scope; no governed-resource impact) | ✅ | settled (reasoning): the effect follows the adopted setting; `env.hcl` drives the switch to Deny. | |

### Module seam variables (proven by Base Edition module tests)

| Decision | Base Edition choice | Enterprise Edition need | Change later | Compatible? | Verified | Source |
| --- | --- | --- | --- | --- | --- | --- |
| Network module `outbound_type` and `firewall_private_ip` | Variables present; `firewall_private_ip = null`; `outbound_type = "userAssignedNATGateway"` | Firewall stack sets `firewall_private_ip`; `outbound_type = "userDefinedRouting"` | in place (variable change + `az aks update --outbound-type`; connection downtime and new egress IP expected) | ✅ (seam) | corrected: 2026-12-07 — `outbound_type` change is supported in-place on BYO VNet clusters. | https://learn.microsoft.com/en-us/azure/aks/egress-outboundtype |
| Network module `ddos_protection_plan_id` | Variable present; `null` default | DDoS stack sets it | in place (plan association) | ✅ (seam) | verified: 2026-12-07 — a DDoS protection plan can be associated with or dissociated from an existing VNet without recreating it. | |
| Edge module `origin_lock` (`X-Azure-FDID` ACL, `AzureFrontDoor.Backend` NSG) | Variable present; empty default | Front Door stack sets it | in place (ACL + NSG update) | ✅ (seam) | verified: 2026-12-07 — NSG rules and Application Gateway routing rules can be added or updated in-place. | |
| PostgreSQL module `cmk_key_id` | `null` (platform-managed keys) | Customer-managed key ID from Key Vault | in place for Storage and PostgreSQL (CMK can be enabled on an existing server/account); 🚩 rebuild for AKS node pools (disk encryption set ID is set at node pool creation — adding CMK to existing pools requires a node pool recreate) | ✅ (seam — variable present, `null` default costs nothing) | settled (ADR 0001 §4 and §6, 2026-12-08) — Base Edition picks `null` because CMK requires a Key Vault key and an access policy setup that costs engineering time and adds key-rotation toil with no cost saving at sandbox scale. The seam ensures the upgrade path exists. | |
| Storage module `cmk_key_id` | `null` (platform-managed keys) | Customer-managed key ID from Key Vault | in place | ✅ (seam) | settled 2026-12-08 — same reasoning as PostgreSQL above. | |
| AKS module `disk_encryption_set_id` | `null` (platform-managed disk encryption) | Disk encryption set resource ID from CMK module | 🚩 rebuild (node pool recreate — disk encryption set ID is set at node pool creation and cannot be changed in-place) | 🚩 no (node pool rebuild). **Fix:** provision CMK disk encryption set before the first cluster build; pass `disk_encryption_set_id` from day one when the customer requires CMK on AKS. | settled 2026-12-08 — node pool must be recreated to change disk encryption settings. CMK on AKS requires planning before cluster creation. | https://learn.microsoft.com/en-us/azure/aks/azure-disk-customer-managed-keys |

### Supporting components

| Decision | Base Edition choice | Enterprise Edition need | Change later | Compatible? | Verified | Source |
| --- | --- | --- | --- | --- | --- | --- |
| Entra license tier | Entra Free with security defaults (fallback path per [11-security.md](11-security.md)) | Entra P2 with PIM, Conditional Access | migration (tenant-level change; affects every subscription) | ✅ (fallback documented) | settled (reasoning): upgrading Entra from Free to P2 is a tenant-level license assignment with no data migration or resource rebuild. | |
| ACR tier and geo-replication | Premium tier; `georeplications = []` (empty list, no replicas); `ghcr.io` as persistent upstream (ADR 0006) | Premium, persistent, geo-replicated — `georeplications = [{ location = "northeurope", zone_redundancy_enabled = true }]` | in place (replication add; each replica is an independent resource) | ✅ — module must expose `georeplications = []` as a variable with an empty-list default; a non-empty value adds replicas without recreating the registry. **Seam test:** `terraform/modules/acr/tests/seam_georeplications.tftest.hcl` — plan with one replica in `northeurope`; asserts the replication resource is planned and the registry is not recreated. Written in phase 3. | verified: 2026-12-07 — geo-replication can be added to an existing Premium registry at any time. | https://learn.microsoft.com/en-us/azure/container-registry/container-registry-skus |
| Key Vault placement | `_global/foundation` persistent, one per env, 90-day soft delete + purge protection (per ADR 0003) | Same, per environment subscription | in place (per-sub replication at bootstrap) | ✅ | verified: 2026-12-07 — soft delete and purge protection can be enabled on existing Key Vaults; per-subscription Key Vaults are created by the bootstrap stack. | |

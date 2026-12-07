# Enterprise Edition Components

Each Enterprise Edition component is a self-contained addition to the Base Edition platform. Nothing in the Base Edition build assumes a component is present; each component plugs into seams that exist in every Base Edition module. Building a component is an ADR, not a configuration flip.

The Base Edition build (phases 1–6) is complete on its own. A component is added when a customer requirement calls for it. This file is the per-component playbook: what the component is, what it plugs into, what it costs, and how to build it.

Related: [ADR 0012](../adr/0012-base-and-enterprise-editions.md) for the design decision; [01-overview.md](01-overview.md) for the component catalog; [07-testing.md](07-testing.md) for the seam tests that prove each interface before the component is built.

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
- AKS clusters must be rebuilt (`outbound_type` is creation-time-fixed). Treat this as the point of no easy return.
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

**Module interface (seam already in `modules/edge`):**

| Input | Base Edition value | Enterprise Edition value |
| --- | --- | --- |
| `origin_lock_header` | `""` (no lock) | `<Front Door ID>` for `X-Azure-FDID` ACL |
| `origin_lock_service_tag` | `""` | `"AzureFrontDoor.Backend"` for NSG rule |

**Plug-in effects:**

- AGC's NSG rule and header ACL are populated from Front Door's output on the next apply; no AKS rebuild.
- TLS terminates at Front Door; AGC receives HTTPS from Front Door's origin pool.

**Cost (West Europe, pay-as-you-go):** Front Door Premium ~€0.012/GB data transfer + ~€0.17/hour base; WAF included. See [Cost Estimate](14-cost-estimate.md).

**Seam tests:** `terraform/modules/edge/tests/seam_frontdoor.tftest.hcl` — plan with non-empty `origin_lock_header`; asserts NSG rule and ACL entries are valid.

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

**Module interface (seam already in `modules/cache`):**

| Input | Base Edition value | Enterprise Edition value |
| --- | --- | --- |
| `redis_host` | in-cluster Redis service DNS | Managed Redis private endpoint FQDN |
| `redis_port` | `6379` | `10000` (Managed Redis TLS port) |

**Plug-in effects:**

- A cluster secret is updated with the new `redis_host` and `redis_port`; Saleor's Helm values pick them up on the next ArgoCD sync. See [Deployment Workflow](08-deployment-workflow.md).
- In-cluster Redis deployment is scaled to zero (Helm value `redis.enabled = false`).

**Cost (West Europe, pay-as-you-go):** Azure Managed Redis Enterprise E10 ~€2.00/hour running. See [Cost Estimate](14-cost-estimate.md).

**Seam tests:** `terraform/modules/cache/tests/seam_managed_redis.tftest.hcl` — plan with non-null `redis_host`; asserts private endpoint and Key Vault secret are valid.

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
- PostgreSQL geo-redundant backup (already an `env.hcl.settings` value in Base Edition prod) is a prerequisite — it must be enabled before this component is built.
- Traffic Manager or Front Door (if already deployed) routes failover traffic.

**`env.hcl` for hub-dr:**
```hcl
locals {
  edition         = "enterprise"
  state_account   = get_env("ARM_STATE_ACCOUNT_HUBDR")
  state_container = "tfstate-hub-dr"
  subscription_id = get_env("ARM_SUBSCRIPTION_ID_HUB")  # or separate DR subscription
  stacks          = ["resource-groups", "network", "acr", "monitoring"]
  settings = {
    region = "northeurope"
  }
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
- State is stored in `tfstate-qa` (a new container in `sttfstateplatform`).

**`env.hcl` for QA:**
```hcl
locals {
  edition         = "enterprise"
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
| `postgres_tier` | `"Burstable"` | `"GeneralPurpose"` (Fabric mirroring requires GP or Memory Optimized) |
| `postgres_version` | `"16"` | `"17"` (required for automatic HA failover with mirroring) |

**Plug-in effects:**

- PostgreSQL tier must be changed to GP before mirroring is enabled. This requires a server rebuild (tier is creation-time-fixed for HA mode). Plan accordingly.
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

**Requirement trigger:** a customer's site has no internet access (regulated, defence, or factory floor), and all container images and Helm charts must be delivered from an offline bundle.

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

All environments share one subscription and one state account (`sttfstateplatform`), with per-environment containers:

| Environment | Container | Pipeline identity |
| --- | --- | --- |
| hub | `tfstate-hub` | `id-oidc-hub` |
| dev | `tfstate-dev` | `id-oidc-dev` |
| prod | `tfstate-prod` | `id-oidc-prod` |

### Per-subscription extension (Enterprise Edition)

When a component requires a separate subscription (QA, DR region, data spoke):

1. Run `terraform/bootstrap/<env>/` (plain Terraform, local state) in the new subscription. This creates the state account or adds a new container to the existing account.
2. Add the per-environment container (`tfstate-qa`, `tfstate-hub-dr`, `tfstate-data`) with its ACL scoped to the new pipeline identity.
3. Add `ARM_SUBSCRIPTION_ID_<ENV>` and `ARM_STATE_ACCOUNT_<ENV>` to the GitHub Actions environment secrets for the new environment.
4. Update `terraform/live/<env>/env.hcl` with `state_account` and `state_container` from the new variables.
5. Apply `_global/foundation` to create the new resource groups and OIDC identity in the new subscription.
6. Continue with the component's normal stack applies.

The root `root.hcl` already reads `local.env.state_account` and `local.env.state_container`, so no changes to `root.hcl` are needed. The move is entirely in `env.hcl` values and GitHub Actions secrets.

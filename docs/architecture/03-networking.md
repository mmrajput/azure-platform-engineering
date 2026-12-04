# Network Architecture

Hub-and-spoke topology covering address space allocation, subnet design, peering, outbound egress, DNS resolution, and private endpoint placement. Network topology is the first document reviewers ask for because every other layer — security, governance, disaster recovery — builds on top of it.

Related files: [Overview](01-overview.md), [Security](11-security.md), [Storage, Backup and DR](13-storage-backup-dr.md), [Deployment Workflow](08-deployment-workflow.md).

---

## Scope in this project

| Part | Status |
| --- | --- |
| Hub and spoke VNets, NSGs, peering, private endpoints, private DNS zones, NAT Gateway | **Demo:** planned in phase 3 |
| Azure Bastion Standard (session-only) | **Demo:** planned in phase 3 |
| App Gateway for Containers delegated subnets | **Demo:** planned in phase 4 |
| Azure Firewall Standard with forced tunnelling (UDR on every spoke) | **Enterprise:** documented |
| VPN Gateway (active-active), DNS Private Resolver, conditional forwarders | **Enterprise:** documented |
| DDoS Network Protection | **Enterprise:** documented |
| VNet flow logs with Traffic Analytics | **Enterprise:** documented |
| Hub-DR and prod-DR VNets in North Europe | **Enterprise:** documented |

---

## Address space allocation

The entire platform fits inside `10.0.0.0/14` for the primary region and `10.1.0.0/14` for the DR region. Each VNet takes a `/20` block (4,094 usable addresses). `/20` is large enough for three-zone AKS clusters with Azure CNI Overlay (nodes consume VNet IPs; pods use an overlay CIDR that does not consume VNet space).

| VNet | CIDR | Region | Tag |
| --- | --- | --- | --- |
| `vnet-hub` | `10.0.0.0/20` | West Europe | Demo |
| `vnet-dev` | `10.0.16.0/20` | West Europe | Demo |
| `vnet-prod` | `10.0.32.0/20` | West Europe | Demo |
| `vnet-qa` | `10.0.48.0/20` | West Europe | Enterprise |
| `vnet-data` | `10.0.64.0/20` | West Europe | Enterprise |
| `vnet-hub-dr` | `10.1.0.0/20` | North Europe | Enterprise |
| `vnet-prod-dr` | `10.1.48.0/20` | North Europe | Enterprise |

**Why `/20` per VNet:** Small enough to avoid wasting RFC-1918 space across many environments, large enough to hold three-zone AKS node pools, private endpoint subnets, and room for new services without renumbering. The `/14` superblock makes spoke ranges easy to summarise in firewall rules and routing tables.

**Azure CNI Overlay:** AKS uses Azure CNI powered by Cilium in overlay mode. Only AKS nodes consume VNet IPs; pods receive addresses from a cluster-internal overlay CIDR (`192.168.0.0/16` by default, configurable per cluster). This means a small node subnet (a `/24` supports 251 nodes after Azure-reserved addresses) covers a large cluster without a matching large VNet subnet for pods. The node subnet size is still the right number to plan for.

---

## Subnet design

### Hub VNet — `10.0.0.0/20`

| Subnet | CIDR | Size | Purpose | Delegation | Tag |
| --- | --- | --- | --- | --- | --- |
| `AzureBastionSubnet` | `10.0.0.0/26` | 64 | Bastion Standard — required name, minimum /26 for IP-based connections | — | Demo |
| `GatewaySubnet` | `10.0.0.64/27` | 32 | VPN Gateway — required name, cannot be changed later | — | Enterprise |
| `snet-runner` | `10.0.0.128/26` | 64 | Container Apps Environment for hub runner; minimum /27, /26 gives headroom | `Microsoft.App/environments` | Demo |
| `snet-resolver-inbound` | `10.0.0.192/28` | 16 | DNS Private Resolver inbound endpoint | `Microsoft.Network/dnsResolvers` | Enterprise |
| `snet-resolver-outbound` | `10.0.0.208/28` | 16 | DNS Private Resolver outbound endpoint | `Microsoft.Network/dnsResolvers` | Enterprise |
| `snet-mgmt-nodes` | `10.0.1.0/24` | 256 | AKS management cluster nodes (Cilium overlay, nodes only) | — | Demo |
| `snet-shared` | `10.0.2.0/24` | 256 | Private endpoints: ACR, hub Key Vault, Blob (state, monitoring) | — | Demo |

Remaining hub space (`10.0.3.0/21`) is reserved for future services added by ADR.

### Dev spoke — `10.0.16.0/20`

| Subnet | CIDR | Size | Purpose | Delegation | Tag |
| --- | --- | --- | --- | --- | --- |
| `snet-dev-nodes` | `10.0.16.0/24` | 256 | AKS dev cluster nodes | — | Demo |
| `snet-dev-endpoints` | `10.0.17.0/26` | 64 | Private endpoints: PostgreSQL dev, Blob dev media | — | Demo |
| `snet-dev-agc` | `10.0.18.0/24` | 256 | App Gateway for Containers; minimum /24 required by the ALB controller | `Microsoft.ServiceNetworking/trafficControllers` | Demo |

### Prod spoke — `10.0.32.0/20`

| Subnet | CIDR | Size | Purpose | Delegation | Tag |
| --- | --- | --- | --- | --- | --- |
| `snet-prod-nodes` | `10.0.32.0/24` | 256 | AKS prod cluster nodes (Enterprise: three zones, on-demand system pool) | — | Demo |
| `snet-prod-endpoints` | `10.0.33.0/26` | 64 | Private endpoints: PostgreSQL prod, Blob prod media, Azure Managed Redis (Enterprise) | — | Demo |
| `snet-prod-agc` | `10.0.34.0/24` | 256 | App Gateway for Containers | `Microsoft.ServiceNetworking/trafficControllers` | Demo |

### Data spoke — `10.0.64.0/20` (Enterprise)

| Subnet | CIDR | Size | Purpose | Delegation | Tag |
| --- | --- | --- | --- | --- | --- |
| `snet-data-gateway` | `10.0.64.0/27` | 32 | VNet data gateway for Fabric PostgreSQL mirroring; minimum /27 | `Microsoft.PowerPlatform/vnetaccesslinks` | Enterprise |
| `snet-data-endpoints` | `10.0.64.32/27` | 32 | Private endpoints for data spoke access to prod PostgreSQL | — | Enterprise |

### DR VNets (Enterprise)

`vnet-hub-dr` (`10.1.0.0/20`) and `vnet-prod-dr` (`10.1.48.0/20`) mirror the primary-region layout. The same Terragrunt modules build them from the `dr` profile with `location = northeurope`. No QA or data spoke in the DR region; the target is a functional prod with its data, not a full copy of the platform.

---

## Peering topology

Hub-and-spoke: every spoke peers bidirectionally with the hub. Spokes do not peer with each other. Traffic between dev and prod must route through the hub, where the firewall sits in the Enterprise design.

```
vnet-hub ──── vnet-dev
   │
   ├──────── vnet-prod
   │
   ├──────── vnet-qa       (Enterprise)
   │
   └──────── vnet-data     (Enterprise)
```

**Peering settings:**

| Setting | Hub → Spoke | Spoke → Hub |
| --- | --- | --- |
| Allow VNet access | Yes | Yes |
| Allow forwarded traffic | Yes | Yes |
| Allow gateway transit | Yes | — |
| Use remote gateways | — | Yes (Enterprise, when GatewaySubnet is provisioned) |

**Use remote gateways** is set on the spoke side so VPN traffic from an on-premises datacenter reaches spokes through the hub gateway without a gateway in every spoke. This setting requires the hub peering to have `Allow gateway transit = true` before the spoke peering is created; Terragrunt dependency order enforces this.

---

## Outbound egress

### Demo: NAT Gateway per VNet

Each VNet has one NAT Gateway with a static public IP. NAT replaces the default load-balancer SNAT rule and eliminates port exhaustion for clusters with many pods making outbound connections.

| Resource | Attached subnets | Static public IP |
| --- | --- | --- |
| `nat-hub` | `snet-mgmt-nodes`, `snet-runner` | `pip-nat-hub` |
| `nat-dev` | `snet-dev-nodes` | `pip-nat-dev` |
| `nat-prod` | `snet-prod-nodes` | `pip-nat-prod` |

The AGC delegated subnets and the private endpoint subnets do not attach to NAT; App Gateway for Containers manages its own outbound, and private endpoints have no outbound traffic.

### Enterprise: Azure Firewall with forced tunnelling

Azure Firewall Standard sits in the hub and processes all traffic leaving the platform. A User Defined Route on every spoke node subnet sends `0.0.0.0/0` to the Firewall's private IP. The Firewall has network rules for required AKS control-plane endpoints, ACR, Key Vault, and Azure APIs, and application rules (FQDN-based) for everything else. All traffic is logged to Log Analytics.

| Step | What happens |
| --- | --- |
| Pod makes outbound connection | Traffic hits UDR on `snet-dev-nodes` or `snet-prod-nodes` |
| UDR redirects to Firewall private IP | Firewall inspects and logs the connection |
| Firewall allows or denies | Based on network rules (IP/port) and application rules (FQDN) |
| Allowed traffic leaves through Firewall's public IP | One public IP per environment label |

**NAT Gateway is removed** when the Firewall is added; the Firewall provides its own SNAT using its public IP. The network module accepts an `outbound_type` variable (`loadBalancer`, `userDefinedRouting`) so the switch is a variable change, not a redesign.

AKS requires `outbound_type = userDefinedRouting` when deploying with an existing UDR. The UDR and Firewall rules must exist before the AKS cluster is created; Terragrunt dependency order enforces this.

---

## Inbound traffic

### Application traffic (Demo): Application Gateway for Containers

Application Gateway for Containers is the managed layer-7 ingress. It is provisioned by Terraform in the AGC delegated subnet and owned by Terraform; ArgoCD owns the Gateway API resources (`Gateway`, `HTTPRoute`) that point traffic to pods.

Traffic path in Demo: `Client → AGC public IP → HTTPRoute → AKS pod`

The AGC subnet must be in the same VNet as the AKS cluster it serves and must be delegated to `Microsoft.ServiceNetworking/trafficControllers` before the ALB controller reconciles the `Gateway` resource. The ALB controller runs as an AKS add-on with a Workload Identity that holds `AppGw for Containers Configuration Manager` on the AGC resource.

### Application traffic (Enterprise): Front Door Premium → AGC via Private Link

In the Enterprise design, Front Door Premium routes public traffic to AGC through a Private Link Service, locking the origin so no client can bypass the WAF by calling the AGC public IP directly.

Traffic path: `Client → Front Door Premium (WAF, CDN, TLS) → Private Link → AGC → HTTPRoute → AKS pod`

The Private Link Service sits in front of AGC's internal load balancer. AGC's public IP has a Network Security Group rule denying all inbound except from the Azure Front Door service tag, as a belt-and-braces control.

### Admin access: Azure Bastion + AKS tunnel

Azure Bastion Standard is provisioned in `AzureBastionSubnet` for sessions that need a UI. For command-line work, `az aks command invoke` reaches the private API without Bastion and without opening any inbound port on the cluster.

The AKS private API has no public endpoint. The API server FQDN resolves to a private IP inside `vnet-hub` through the AKS-managed private DNS zone. Any VNet that peers with the hub and has the private DNS zone linked resolves the FQDN correctly.

---

## Private DNS zones

Private DNS zones are owned in one of two places: zones for resources whose lifecycle is session-scoped live in `hub/01-network`, and zones for resources whose lifecycle is persistent live in `_global/foundation`. In both cases the zone is linked to every VNet that needs to resolve it, so resolution is uniform across VNets.

| Zone | Purpose | Owner | Linked to |
| --- | --- | --- | --- |
| `privatelink.postgres.database.azure.com` | PostgreSQL Flexible Server | `hub/01-network` | Hub, dev, prod, QA, data (Enterprise) |
| `privatelink.vaultcore.azure.net` | Key Vault (persistent — see [ADR 0003](../adr/0003-persistent-key-vault.md)) | `_global/foundation` | Hub, dev, prod, QA |
| `privatelink.azurecr.io` | ACR | `hub/01-network` | Hub, dev, prod, QA |
| `privatelink.blob.core.windows.net` | Blob Storage | `hub/01-network` | Hub, dev, prod, QA, data (Enterprise) |
| `privatelink.<region>.azmk8s.io` | AKS private API server | `hub/01-network` | Hub and all spokes that run AKS clusters |
| `privatelink.servicebus.windows.net` | Service Bus (future) | `hub/01-network` | Hub |

**Who creates the AKS zone:** `hub/01-network` creates `privatelink.<region>.azmk8s.io` once and links it to every VNet (hub and all spokes). Every AKS cluster is created with `private_dns_zone_id` pointing at that zone, so ArgoCD and the hub runner — which sit in the hub VNet — can resolve each spoke's private API name without the zone being linked per-cluster. **Ordering, enforced by Terragrunt dependencies:** the zone exists and the cluster's user-assigned identity holds Private DNS Zone Contributor on the zone and Network Contributor on its subnet **before** the cluster is created. Both role assignments are part of the `aks` module and its tests; the ordering is the single source of truth and lives in [Deployment Workflow](08-deployment-workflow.md).

**DNS resolution flow for a pod querying a private endpoint:**

```
Pod
 └─→ CoreDNS (in-cluster, 53/UDP)
      └─→ Azure DNS resolver (168.63.129.16)
           └─→ Private DNS zone linked to VNet?
                ├─ Yes → returns private IP of private endpoint  ✓
                └─ No  → public DNS resolution (blocked by Azure Policy)
```

**Enterprise: DNS Private Resolver for hybrid resolution**

When the VPN Gateway is active, on-premises machines need to resolve Azure private endpoint FQDNs, and Azure pods may need to resolve on-premises FQDNs. The DNS Private Resolver provides inbound and outbound endpoints in the hub:

- **Inbound endpoint** (`snet-resolver-inbound`): on-premises machines forward `*.privatelink.*` queries here; the resolver answers from the linked private DNS zones.
- **Outbound endpoint** (`snet-resolver-outbound`): a forwarding ruleset sends queries for the on-premises domain to the on-premises DNS server over the VPN.

Without the VPN Gateway, the DNS Private Resolver serves no purpose and is not provisioned.

---

## Network Security Groups

One NSG per subnet, applied at subnet level (not NIC level) for consistency. NSGs use service tags wherever possible instead of IP ranges, so rules remain valid as Azure infrastructure changes.

### Key allow rules — AKS node subnets (`snet-mgmt-nodes`, `snet-dev-nodes`, `snet-prod-nodes`)

| Priority | Direction | Source | Destination | Port | Reason |
| --- | --- | --- | --- | --- | --- |
| 100 | Inbound | `AzureLoadBalancer` | `VirtualNetwork` | Any | Azure load balancer health probes |
| 110 | Inbound | `VirtualNetwork` | `VirtualNetwork` | Any | Node-to-node and pod-to-node traffic |
| 200 | Outbound | `VirtualNetwork` | `AzureCloud` | 443 | Kube API, ACR, Key Vault, Azure Monitor |
| 210 | Outbound | `VirtualNetwork` | `AzureMonitor` | 443 | Log Analytics and Azure Monitor ingestion |
| 4000 | Inbound | `Internet` | Any | Any | **Deny** (overrides default allow) |

AKS requires specific outbound ports for control-plane communication (port 443 and 1194/UDP for the tunnel). The full list is in the [AKS egress requirements](https://learn.microsoft.com/en-us/azure/aks/limit-egress-traffic) and is enforced by Firewall application rules in the Enterprise design.

### Key allow rules — private endpoint subnets (`snet-shared`, `snet-*-endpoints`)

Private network policies are disabled on the subnet (required for private endpoints). NSG rules allow inbound only from the node subnets in the same or peered VNets; direct inbound from the internet is denied by default.

### Key allow rules — AGC delegated subnets (`snet-*-agc`)

Application Gateway for Containers manages its own security groups via the ALB controller. The NSG on the delegated subnet must allow inbound port 443 from `Internet` (the AGC public listener) and all traffic from the `GatewayManager` and `AzureLoadBalancer` service tags. In the Enterprise design, the inbound-from-Internet rule is replaced by an inbound rule from the `AzureFrontDoor.Backend` service tag.

### Key allow rules — `AzureBastionSubnet`

Standard Bastion requires inbound 443 from `Internet`, inbound 443 and 8080 from `GatewayManager`, and several inter-subnet rules for the data plane. The exact rule set is documented by Microsoft and must not be deviated from; Azure Policy flags non-compliant Bastion subnets.

---

## Network module interface

The Terragrunt network module (`terraform/modules/network`) exposes these variables so the same code builds hub, dev, prod and DR VNets from different `env.hcl` values:

```hcl
variable "address_space"       {}  # e.g. ["10.0.0.0/20"]
variable "subnets"             {}  # map of subnet name → { cidr, delegation, service_endpoints }
variable "nat_gateway_enabled" {}  # false when outbound_type = userDefinedRouting
variable "outbound_type"       {}  # "loadBalancer" (Demo) or "userDefinedRouting" (Enterprise)
variable "peering_hub_id"      {}  # empty string in the hub itself
variable "private_dns_zone_ids"{}  # list of zone resource IDs to link
variable "bastion_enabled"     {}  # false in spokes and in DR unless needed
variable "firewall_private_ip" {}  # required when outbound_type = userDefinedRouting
```

Environment-specific values come from `env.hcl`; topology values (which subnets, whether Firewall is active) come from the profile (`_profiles/demo.hcl` or `_profiles/enterprise.hcl`).

---

## Design decisions and alternatives

| Decision | Chosen | Rejected alternatives |
| --- | --- | --- |
| **Pod IP model** | Azure CNI Overlay (pods use overlay CIDR, nodes use VNet IPs) | Azure CNI without overlay: requires a large pod subnet that exhausts VNet space for large clusters; Kubenet: not supported with Cilium |
| **Outbound egress (Demo)** | NAT Gateway per VNet (fixed IP, no SNAT exhaustion) | Load-balancer outbound rules: SNAT port exhaustion risk; a shared NAT across VNets: not possible, NAT only serves subnets in its own VNet |
| **Outbound egress (Enterprise)** | Azure Firewall with forced tunnelling | Third-party NVA: licence cost and patching; Firewall Basic: lower throughput, no IDPS |
| **Inbound layer-7** | Application Gateway for Containers (Gateway API) | NGINX in-cluster: you run and patch it; Application Gateway v2 with AGIC: older API model, slower HTTPRoute updates |
| **Private DNS zone ownership** | Hub owns all zones, linked to all VNets | Zones per spoke: splits resolution; each spoke has its own records for the same service, causing drift and inconsistency |
| **AKS private API DNS** | **Hub-owned zone (BYO):** `hub/01-network` creates `privatelink.<region>.azmk8s.io`, links it to every VNet, and each cluster passes the zone's ID in `private_dns_zone_id`; the cluster's identity holds Private DNS Zone Contributor before creation | AKS-managed zone (zone created by the cluster, linked only to its own VNet): simplest but ArgoCD and the hub runner cannot resolve spoke API names across peered VNets without an extra link added after the fact — exactly the dependency the hub-owned zone avoids |
| **Inter-spoke routing** | Through hub (no spoke-to-spoke peering) | Full mesh peering: n*(n-1)/2 peerings; every spoke has a firewall path to every other, defeating centralised inspection |

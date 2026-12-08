# ADR 0014 — AKS pod CIDR

- **Status:** Accepted
- **Decided by:** Mahmood Rajput, 2026-12-08
- **Applies to:** every AKS cluster — dev, prod, management. Creation-time-fixed; changing requires a cluster rebuild.
- **Requirement IDs:** FR-11 (hybrid connectivity), NFR-04 (load targets), CON-01 (Azure-only).

Revised 2026-12-08: wording shortened; decision unchanged.

## Context

`03-networking.md` states the Azure CNI Overlay pod CIDR default is `192.168.0.0/16`. Azure's documented default for Azure CNI Overlay is `10.244.0.0/16`. The discrepancy must be resolved before the AKS module is written because pod CIDR is set at cluster creation and cannot be changed without rebuilding the cluster.

Beyond the doc discrepancy, the choice of range matters for the platform's target customer — a regulated German enterprise with an on-premises data centre. If pods select source IPs from a range that also appears in customer routing tables (e.g. `192.168.0.0/16` for office subnets, or any `10.x` range for existing corporate VLANs), traffic destined for those on-premises subnets will match the pod overlay CIDR instead of the VPN route and will be dropped.

Pod CIDR is cluster-internal (Azure CNI Overlay: only AKS nodes consume VNet IPs; pod IPs are overlay-only and do not enter the VNet fabric). The concern is not VNet routing but application-layer routing: a pod trying to reach `192.168.1.0/24` on-premises will not get a route if the cluster kernel sees that CIDR as local.

**The range must avoid:**
1. `10.0.0.0/8` — used by hub and spoke VNets in this design (`10.0.0.0/14`), and commonly used for corporate on-premises networks.
2. `192.168.0.0/16` — common for home networks, small office networks, and many German enterprise on-premises subnets. Placing pod IPs here conflicts with any on-prem `192.168.x.x` subnet reachable over VPN.
3. `172.16.0.0/12` — commonly used by Docker (`172.17.0.0/16` default bridge) and many corporate VMware/Hyper-V environments.
4. `169.254.0.0/16` — link-local; reserved.
5. `100.64.0.0/10` — RFC 6598 Shared Address Space; often used by carrier-grade NAT; avoid overlap with ISP infrastructure if pods must reach external carriers.

## Options

### Option 1 — `172.20.0.0/16` (recommended)

Within the RFC-1918 `172.16.0.0/12` block but outside the Docker default (`172.17.0.0/16`) and above the range most corporate VMware deployments use (`172.16.x.x` to `172.18.x.x`). German enterprise on-premises networks rarely use `172.20.x.x` or above; it is a common convention to leave this range free.

Familiar to operators (RFC-1918; plain decimal notation). `/16` provides 65,536 pod IPs per cluster — enough for large multi-zone clusters.

**Conflicts possible:** a corporate network that deliberately uses `172.20.0.0/16` for its own subnets. Mitigation: check the customer's IP address plan at onboarding and use a different `/16` within `172.16.0.0/12` if needed (e.g. `172.21.0.0/16`).

### Option 2 — `10.244.0.0/16`

Azure's documented default for Azure CNI Overlay. Does not overlap with this design's hub and spoke ranges (`10.0.0.0/14`). However, `10.244.0.0/16` falls in the `10.x` space that many German corporate on-premises networks use across their full /8 allocation. A customer with a large legacy IP plan may have on-premises subnets in `10.244.x.x`.

No advantage over Option 1 for this platform; it only shifts the conflict risk from `192.168.x.x` to `10.x` space, which is broader.

### Option 3 — `192.168.0.0/16`

What the networking doc currently states. Azure CNI Overlay may use this range internally by default in some versions, but it is the highest-conflict choice for hybrid connectivity: German enterprise on-premises networks and home/office networks frequently use `192.168.x.x`. Keeping this range requires documenting a known hybrid connectivity conflict and asking every customer to confirm their on-premises plan excludes `192.168.x.x`.

Not recommended as the default.

### Option 4 — `100.96.0.0/16`

Within RFC 6598 (100.64.0.0/10, Shared Address Space). Never routed in private RFC-1918 networks and never assigned in public Internet routing. Zero overlap risk with any customer on-premises network.

Less familiar to operators; requires explanation every time it appears in a routing table or NSG log. Not worth the unfamiliarity given that Option 1 is similarly safe for the target customer profile.

## Recommendation

**Option 1 — `172.20.0.0/16`.**

Safe for the target customer profile (regulated German enterprise with on-premises connectivity). Familiar RFC-1918 notation. Avoids all three major conflict classes. If a specific customer uses `172.20.x.x` on-premises, change the value in the AKS module's `env.hcl` setting before the cluster is created — this is a one-line change in the input variable, not a module code change.

**`env.hcl.settings.aks` entry:**
```hcl
aks = {
  pod_cidr = "172.20.0.0/16"
}
```

**AKS module input:**
```hcl
variable "pod_cidr" {
  type    = string
  default = "172.20.0.0/16"
}
```

**Cost:** no cost impact. Pod CIDR is an overlay; it does not consume VNet address space.

**Creation-time register:** add a row for pod CIDR. Base Edition picks `172.20.0.0/16`; Enterprise Edition (hybrid connectivity via VPN Gateway) must verify the customer's on-premises plan excludes this range before the cluster is created.

## Consequences

- `03-networking.md` is updated: the pod CIDR line no longer mentions a default; it names the explicit module value `172.20.0.0/16` (see this ADR).
- Creation-time register row added in `enterprise-components.md`: pod CIDR is creation-time-fixed (cluster rebuild to change); Base Edition picks `172.20.0.0/16`; Enterprise Edition pre-step: verify customer on-premises plan excludes this range.
- At customer onboarding: include "verify `172.20.0.0/16` is not in use on-premises" in the network pre-check checklist.

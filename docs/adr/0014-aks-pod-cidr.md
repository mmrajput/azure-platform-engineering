# ADR 0014 — AKS pod CIDR

- **Status:** Accepted
- **Decided by:** Mahmood Rajput, 2026-12-08
- **Applies to:** every AKS cluster — dev, prod, management. Creation-time-fixed; changing requires a cluster rebuild.
- **Requirement IDs:** FR-11 (hybrid connectivity), NFR-04 (load targets), CON-01 (Azure-only).

Revised 2026-12-08: wording shortened; decision unchanged.
Revised 2026-12-22: shortened to Decision and Consequences; decision unchanged.

## Decision

The Azure CNI Overlay pod CIDR is **`172.20.0.0/16`** on every cluster. It is set at cluster creation and cannot change without a rebuild, so the range must not collide with on-premises networks reachable over VPN. A pod that tries to reach an on-premises subnet inside its own overlay range finds no route.

`172.20.0.0/16` avoids the conflict classes that matter for a regulated German enterprise: `10.0.0.0/8` (this design's VNets and many corporate networks), `192.168.0.0/16` (office and on-premises subnets), and `172.17.0.0/16` (Docker default) with the low `172.16–172.18` range used by VMware. It gives 65,536 pod IPs per cluster and does not use VNet address space.

Rejected:

- `10.244.0.0/16` (Azure's documented default) only moves the conflict risk into the broader `10.x` space.
- `192.168.0.0/16` (the previous value in `03-networking.md`) is the highest-conflict choice for hybrid connectivity.
- `100.96.0.0/16` has zero overlap risk but is unfamiliar to operators, and `172.20.0.0/16` is similarly safe for the target customer.

The value lives in `env.hcl.settings.aks.pod_cidr` and as the default of the AKS module variable `pod_cidr`. A customer who uses `172.20.x.x` on-premises changes this one value before the cluster is created, for example to `172.21.0.0/16`.

## Consequences

- `03-networking.md` names the explicit value `172.20.0.0/16` and no longer states a default.
- The creation-time register in `enterprise-components.md` has a pod CIDR row: Base Edition uses `172.20.0.0/16`; Enterprise Edition must verify the customer's on-premises plan excludes it before the cluster is created.
- The customer network pre-check includes "verify `172.20.0.0/16` is not in use on-premises".
- No cost impact.

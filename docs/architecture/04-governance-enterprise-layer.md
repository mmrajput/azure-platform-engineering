# Enterprise Azure Layer

This layer covers governance, privileged access, Azure-native delivery, hybrid networking and day-two AKS operations — the foundation every production Azure platform needs. Most of it costs almost nothing to run, and it lives in the persistent `_global` layer (see [Infrastructure as Code](05-iac-terragrunt.md)), so it is built once and survives every teardown.

## Management group hierarchy

```mermaid
%%{init: {"theme": "base", "themeVariables": {"fontSize": "16px", "lineColor": "#64748b", "primaryTextColor": "#ffffff"}}}%%
flowchart TD
    ROOT[Tenant Root Group]
    PLAT[mg-platform]
    LZ[mg-landingzones]
    PRODMG[mg-prod]
    NONPROD[mg-nonprod]
    SAND[mg-sandbox]
    DECOM[mg-decommissioned]
    HUB([sub-hub])
    PROD([sub-prod])
    DATA([sub-data])
    DEV([sub-dev])
    QA([sub-qa])

    ROOT --> PLAT --> HUB
    ROOT --> LZ
    LZ --> PRODMG --> PROD
    PRODMG --> DATA
    LZ --> NONPROD --> DEV
    NONPROD --> QA
    ROOT --> SAND
    ROOT --> DECOM

    classDef mg fill:#1d4ed8,stroke:#1e3a8a,stroke-width:2px,color:#ffffff,font-weight:bold
    classDef sub fill:#15803d,stroke:#14532d,stroke-width:2px,color:#ffffff,font-weight:bold
    linkStyle default stroke:#64748b,stroke-width:2.5px
    class ROOT,PLAT,LZ,PRODMG,NONPROD,SAND,DECOM mg
    class HUB,PROD,DATA,DEV,QA sub
```

Policies are assigned at the highest level where they apply and inherited below it. Built-in definitions are used wherever one exists.

| Scope | Policy assignments |
| --- | --- |
| Tenant root | Allowed regions; required tags `env`, `owner`, `cost-center`, `edition`; inherit `env` and `cost-center` from the resource group when missing (this tags the resources AKS creates in its node resource group); audit missing diagnostic settings |
| mg-landingzones | Deny public IPs on NICs; deny public network access on Storage, Key Vault and PostgreSQL, with one recorded exemption for the Terraform state account; AKS must be private; no privileged containers; images from ACR only (system namespaces excluded) |
| mg-prod (prod resource group scope in Base Edition) | Prod-grade `require-*` rules: require zone-redundant SKUs, geo-redundant PostgreSQL backup and 35-day retention; delete locks on data resources always. Effect is **Audit** in Base Edition (Base Edition prod is deliberately Burstable and single-zone, so denying non-compliant resources there would block intended configuration). Effect is switched to **Deny** when the environment's `env.hcl.settings` adopt the requirement (e.g. `postgres.ha_mode = "ZoneRedundant"`, `aks.zones = [1,2,3]`). |
| **This subscription** | **Budget guard:** Deny a named list of expensive SKUs and services (Azure Firewall, Front Door Premium, VPN Gateway above Basic, DNS Private Resolver, DDoS Network Protection, Azure Managed Grafana, Microsoft Sentinel, Microsoft Fabric capacity, PostgreSQL General Purpose or higher with `HighAvailability.Mode = ZoneRedundant`, Storage `account_replication_type = RA-GZRS` outside the state resource group, Azure Managed Redis) + a €500 budget alert. This is Guard 4 from [ADR 0001](../adr/0001-base-and-enterprise-editions.md) point 8. A time-boxed exemption (scoped to a single resource group, with an expiry date and a reason) is available for spikes and for the first Enterprise Edition component a customer needs. |
| mg-sandbox | Budget alerts only |

The prod-grade `require-*` rules are assigned at the prod resource group scope in Base Edition (and at the prod subscription scope after the Enterprise Edition subscription split). They are not keyed on an edition tag. When Base Edition prod's `settings` adopt the requirement, the assignment is switched to effect **Deny**, enforcing the requirement rather than auditing it. `env.hcl` is the single place that drives the effect.

**Single-subscription Base Edition:** the hierarchy is created as shown, but only one subscription exists and it sits under mg-landingzones. Policies written for mg-prod are assigned at the scope of the prod resource groups instead. The assignment scope is a Terraform variable, so the same code applies at management-group scope in an enterprise with per-environment subscriptions.

**State account exemption:** GitHub-hosted runners and the engineer's machine reach the Terraform state account over its public endpoint, with shared keys disabled and Entra ID as the only authentication. That breaks the "deny public network access" rule on purpose, so the account gets a policy exemption with a reason and an expiry date, recorded in an ADR. The first-time ordering (exemption and rule created together, state account created before the rule exists) is described in [`bootstrap.md`](bootstrap.md).

**Policy propagation delay:** Azure Policy takes **5–30 minutes** to take effect after an assignment is created. A session that applies a stack during that window would see "no deny" and misread it as "compliant". Two things handle this:

- `_global/governance` is applied once in phase 2 and then survives every teardown, so the wait is paid once in the whole project, not every session.
- Phase 2 ends with `scripts/smoke/wait-for-policy.sh`: it creates a deliberately non-compliant resource in `rg-ci-test` and polls for the budget-deny Policy deny or an Activity Log `PolicyEvaluationDetails` event, with a 30-minute timeout. Phase 2 is not released until it passes. The same script is re-run after any later governance edit, before any dependent apply.

Normal sessions after phase 2 do not pay this wait. See [`bootstrap.md`](bootstrap.md) for the full order on a fresh tenant.

## Must-have components

| Component | What gets built | Why it's here |
| --- | --- | --- |
| Management groups and Azure Policy | The hierarchy above, policy initiatives per level, exemptions with expiry, compliance view in the portal; all in `_global/governance` | Prevents non-compliant resources at the API level, before Terraform runs |
| Governance as Terraform | The same toolchain, tests and Conftest checks as the rest of the platform; CI plans it with a read-only identity, the engineer applies it. An ADR records why Terraform and not Bicep here, and when Bicep or Azure Verified Modules for Bicep would be the better choice (an Azure-only team, day-zero support for new resource types) | Governance is code: versioned, reviewed and testable like any other module |
| Access model with PIM | Entra groups per role; PIM-eligible Owner and Contributor with approval and time limits, approved by a second admin identity, because a requester can never approve their own activation; Azure RBAC for Kubernetes; AKS local accounts disabled; two break-glass accounts with permanent roles. PIM and Conditional Access need Entra ID P2; the licence plan and safe fallback are in [Security](11-security.md) | No permanent privileged access; every admin action is time-limited and logged |
| GitHub Actions with OIDC | PR checks on every pull request (`terragrunt hcl fmt --check`, `fmt`, `validate`, `tflint`, `checkov`, `terraform test` for changed modules, `terragrunt plan` on the changed stacks against Azure, and Conftest on those plans); integration tests on module version tags; smoke tests after every apply; a separate apply workflow for prod running through a GitHub environment — prod required reviewers: none in Base Edition (one engineer owns the platform end to end), enabled when a second engineer joins (see [ADR 0002](../adr/0002-prod-approval-gate.md)); federated credentials, no stored secrets; jobs that need a private network on the hub runner (see [Deployment Workflow](08-deployment-workflow.md)) | Safe prod deployments with no stored secrets and an auditable apply gate |
| DNS and egress | Base Edition: privatelink zones, including the AKS API zone, linked to every VNet; a NAT Gateway per VNet with `outbound_type = "userAssignedNATGateway"`. Enterprise Edition components (documented): DNS Private Resolver in the hub with conditional forwarders both ways; Azure Firewall with route tables sending `0.0.0.0/0` and AKS `outbound_type = "userDefinedRouting"` | Private endpoints resolve from any spoke; Enterprise Edition adds on-prem forwarding and egress filtering |

## Should-have components

- **AKS operations:** auto-upgrade channel plus planned maintenance windows, node OS upgrade channel, separate system and user node pools, the cluster autoscaler, KEDA add-on, VPA in recommendation mode. Node Auto Provisioning is not used: it does not support stopping a cluster and adds little to clusters that live a few hours. Blue/green node pool upgrades are documented for long-lived customer clusters only.
- **AKS module — explicit inputs (never left to provider defaults).** Every cluster is created with the following set to an explicit value in the `aks` module, so a provider default change can never silently alter the posture:
  - `kubernetes_version` — pinned to a supported minor (e.g. `"1.30"`); never `null` and never "latest". The automatic channel below handles patch upgrades.
  - `automatic_channel_upgrade = "patch"` — patch upgrades only; minor upgrades land through a PR that bumps `kubernetes_version`.
  - `node_os_channel_upgrade = "NodeImage"` — AKS-managed node image refresh, aligned with the maintenance window.
  - `workload_identity_enabled = true` and `oidc_issuer_enabled = true` — both are prerequisites for the workload identities in [`10-workload-contract.md`](10-workload-contract.md) and for the ArgoCD cluster-secret bridge in [Deployment Workflow](08-deployment-workflow.md).
  - `azure_policy_enabled = true` — the Azure Policy add-on is on from the moment the cluster exists, so the baseline initiative starts evaluating before the first workload runs ([Security](11-security.md) — Admission layer).
  - `role_based_access_control_enabled = true` with `azure_rbac_enabled = true` and `local_account_disabled = true` — Entra ID is the only path to the API.
  - `private_cluster_enabled = true` and `private_dns_zone_id` — set to the hub-owned zone created in `hub/01-network` ([Networking](03-networking.md) — AKS private API DNS).
  - `network_plugin = "azure"`, `network_plugin_mode = "overlay"`, `network_dataplane = "cilium"` — the three settings together produce Azure CNI Overlay powered by Cilium. All three are required: miss any one and the cluster lands on a different CNI (`azurerm` defaults `network_plugin` to `kubenet`, which is on retirement track for 31 March 2028 and has no Cilium at all; `network_plugin = "azure"` without `network_dataplane = "cilium"` uses kube-proxy and gives no eBPF data plane). The overlay pod CIDR is set in the module alongside these (see [Networking](03-networking.md) — Azure CNI Overlay).
  - `sku_tier` — set from `env.hcl.settings.aks.sku_tier` (`"Free"` in Base Edition dev, `"Standard"` in Base Edition prod with that setting, `"Standard"` always when the uptime SLA is required).
  - `outbound_type` — set from `env.hcl.settings.aks.outbound_type` (`"userAssignedNATGateway"` in Base Edition; `"userDefinedRouting"` when Azure Firewall Enterprise Edition component is added).
  - Node pools: `enable_host_encryption = true` and `enable_node_public_ip = false` on every pool; `ssh_access = "Disabled"` (see [Security](11-security.md) phase 3).

  The module's `tests/` covers each input with a negative test (per the definition of done in [Testing](07-testing.md)).
- **Paired-region disaster recovery (Enterprise Edition component):** geo-redundant PostgreSQL backups (a Base Edition prod setting), ACR geo-replication, a second Front Door origin, and a written recovery target and runbook for losing the region. Strategy, region choice and phases are in [Storage, Backup and DR](13-storage-backup-dr.md); regional DR is an Enterprise Edition component documented in [Enterprise Components](enterprise-components.md), not built in this project.
- **Defender for Containers:** switched on by the `defender` flag; security score and AKS findings reviewed in the weekly operations check.
- **Azure-native monitoring for Azure resources:** diagnostic settings to the persistent Log Analytics workspace with cheap log plans and a daily cap, Azure Monitor alerts on PaaS metrics, Service Health and Resource Health, and a readiness alert on the management cluster. VNet flow logs with Traffic Analytics are an Enterprise Edition component. Kubernetes stays on the self-hosted stack; Azure Managed Grafana is an Enterprise Edition component for one view of both. See [Observability](12-observability.md).
- **Cost governance:** tags enforced and inherited by policy, budgets per environment, cost exports to persistent Blob Storage, Kubernetes cost allocation, Azure Advisor reviews; reservations and savings plans only for resources that run all year, which in this project means none (see FinOps in [Cost Estimate](14-cost-estimate.md)).

**Build first:** management groups and policy, then PIM and Azure RBAC for AKS. They are cheap to run and asked about most.

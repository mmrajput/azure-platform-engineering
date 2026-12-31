# Enterprise Azure Layer

*Owner: Mahmood Rajput · Status: planned · ADRs: [0001](../adr/0001-base-and-enterprise-editions.md), [0002](../adr/0002-prod-approval-gate.md)*

This layer covers governance, privileged access, Azure-native delivery, hybrid networking and day-two AKS operations. Most of it costs almost nothing to run and lives in the persistent `_global` layer (see [Infrastructure as Code](05-iac-terragrunt.md)), built once and surviving every teardown.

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
| mg-prod (prod resource group scope in Base Edition) | Prod-grade `require-*` rules: require zone-redundant SKUs, geo-redundant PostgreSQL backup and 35-day retention; delete locks on data resources always. The PostgreSQL rules (zone-redundant HA, geo-redundant backup, 35-day retention) have effect **Deny** in Base Edition, because prod PostgreSQL adopts those settings ([ADR 0021](../adr/0021-prod-postgresql-general-purpose.md)), and so does the zone-redundant rule for prod storage, because prod media adopts ZRS ([ADR 0022](../adr/0022-prod-media-zone-redundant-storage.md)). The other `require-*` rules have effect **Audit** and are switched to **Deny** when the environment's `env.hcl.settings` adopt the requirement (e.g. `aks.zones = [1,2,3]`). |
| **This subscription** | **Budget guard:** Deny a named list of expensive SKUs and services (Azure Firewall, Front Door Premium, VPN Gateway above Basic, DNS Private Resolver, DDoS Network Protection, Azure Managed Grafana, Microsoft Sentinel, Microsoft Fabric capacity, PostgreSQL General Purpose or higher with `HighAvailability.Mode = ZoneRedundant`, Storage `account_replication_type = RA-GZRS` outside the state resource group, Azure Managed Redis) + a €500 budget alert. This is Guard 4 from [ADR 0001](../adr/0001-base-and-enterprise-editions.md) point 8. The PostgreSQL rule is its own policy assignment with one permanent scope exclusion (`notScopes`) for `rg-prod-postgres`, and a second Deny policy on that resource group allows only `GP_Standard_D2ds_v5` ([ADR 0021](../adr/0021-prod-postgresql-general-purpose.md)). Excluded scopes do not appear in the compliance view, so the Conftest rules in [Testing](07-testing.md) cover both policies. A time-boxed exemption (scoped to a single resource group, with an expiry date and a reason) is available for spikes and for the first Enterprise Edition component a customer needs. |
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
| Access model with PIM | Entra groups per role; PIM-eligible Owner and Contributor (approval required, requester cannot self-approve); Azure RBAC for Kubernetes; AKS local accounts disabled; two break-glass accounts with permanent roles. License plan and fallback in [Security](11-security.md) | No permanent privileged access; every admin action is time-limited and logged |
| GitHub Actions with OIDC | PR checks (`hcl fmt`, `validate`, `tflint`, `checkov`, `terraform test`, `terragrunt plan`, Conftest); integration tests on module tags; smoke tests after every apply; prod apply via a GitHub environment (see [ADR 0002](../adr/0002-prod-approval-gate.md)); federated credentials, no stored secrets; private-network jobs on the hub runner (see [Deployment Workflow](08-deployment-workflow.md)) | Safe prod deployments with no stored secrets and an auditable apply gate |
| DNS and egress | Base Edition: privatelink zones, including the AKS API zone, linked to every VNet; a NAT Gateway per VNet with `outbound_type = "userAssignedNATGateway"`. Enterprise Edition components (documented): DNS Private Resolver in the hub with conditional forwarders both ways; Azure Firewall with route tables sending `0.0.0.0/0` and AKS `outbound_type = "userDefinedRouting"` | Private endpoints resolve from any spoke; Enterprise Edition adds on-prem forwarding and egress filtering |

## Should-have components

- **AKS operations:** auto-upgrade channel plus planned maintenance windows, node OS upgrade channel, separate system and user node pools, the cluster autoscaler, KEDA add-on, VPA in recommendation mode. Node Auto Provisioning is not used: it does not support stopping a cluster and adds little to clusters that live a few hours. Blue/green node pool upgrades are documented for long-lived customer clusters only.
- **AKS module — explicit inputs (never left to provider defaults).** Every cluster is created with an explicit value in the `aks` module so a provider default change cannot silently alter the posture. Required inputs include: `kubernetes_version` (pinned minor, never `null` or "latest"); `automatic_channel_upgrade = "patch"`; `node_os_channel_upgrade = "NodeImage"`; `workload_identity_enabled = true` and `oidc_issuer_enabled = true` (prerequisites for [workload identities](10-workload-contract.md) and the [cluster-secret bridge](08-deployment-workflow.md)); `azure_policy_enabled = true`; `role_based_access_control_enabled = true`, `azure_rbac_enabled = true`, `local_account_disabled = true`; `private_cluster_enabled = true` with `private_dns_zone_id` pointing to the hub-owned zone ([Networking](03-networking.md)); `network_plugin = "azure"`, `network_plugin_mode = "overlay"`, `network_dataplane = "cilium"` (all three required — without `network_dataplane = "cilium"`, `network_plugin` defaults to `kubenet` or kube-proxy instead of Cilium — see [Networking](03-networking.md)); `sku_tier` from `env.hcl.settings.aks.sku_tier` and `outbound_type` from `env.hcl.settings.aks.outbound_type`; `enable_host_encryption = true`, `enable_node_public_ip = false`, `ssh_access = "Disabled"` on all node pools. The module's `tests/` covers each input (see [Testing](07-testing.md)).
- **Paired-region disaster recovery (Enterprise Edition component):** geo-redundant PostgreSQL backups (a Base Edition prod setting), ACR geo-replication, a second Front Door origin, and a written recovery target and runbook for losing the region. Strategy, region choice and phases are in [Storage, Backup and DR](13-storage-backup-dr.md); regional DR is an Enterprise Edition component documented in [Enterprise Components](enterprise-components.md), not built in this project.
- **Defender for Containers:** switched on by the `defender` flag; security score and AKS findings reviewed in the weekly operations check.
- **Azure-native monitoring for Azure resources:** diagnostic settings to the persistent Log Analytics workspace with cheap log plans and a daily cap, Azure Monitor alerts on PaaS metrics, Service Health and Resource Health, and a readiness alert on the management cluster. VNet flow logs with Traffic Analytics are an Enterprise Edition component. Kubernetes stays on the self-hosted stack; Azure Managed Grafana is an Enterprise Edition component for one view of both. See [Observability](12-observability.md).
- **Cost governance:** tags enforced and inherited by policy, budgets per environment, cost exports to persistent Blob Storage, Kubernetes cost allocation, Azure Advisor reviews; reservations and savings plans only for resources that run all year, which in this project means none (see FinOps in [Cost Estimate](14-cost-estimate.md)).

**Build first:** management groups and policy, then PIM and Azure RBAC for AKS. They are cheap to run and asked about most.

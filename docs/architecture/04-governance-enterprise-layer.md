# Enterprise Azure Layer

This layer adds what Azure interviewers check first: governance, privileged access, Azure-native delivery, hybrid networking and day-two AKS operations. Most of it costs almost nothing to run, and it lives in the persistent `_global` layer (see [Infrastructure as Code](05-iac-terragrunt.md)), so it is built once and survives every teardown.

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
| Tenant root | Allowed regions; required tags `env`, `owner`, `cost-center`, `profile`; inherit `env` and `cost-center` from the resource group when missing (this tags the resources AKS creates in its node resource group); audit missing diagnostic settings |
| mg-landingzones | Deny public IPs on NICs; deny public network access on Storage, Key Vault and PostgreSQL, with one recorded exemption for the Terraform state account; AKS must be private; no privileged containers; images from ACR only (system namespaces excluded) |
| mg-prod | For resources tagged `profile = enterprise`: require zone-redundant SKUs, geo-redundant PostgreSQL backup and 35-day retention; delete locks on data resources always |
| **This subscription (Demo)** | **Deny any resource with tag `profile = enterprise`.** Guard 4 from [ADR 0001](../adr/0001-enterprise-modules-in-repo.md): Enterprise components live in the repository but are never deployed here. The assignment is removed when the subscription is moved into the Enterprise five-subscription layout. |
| mg-sandbox | Budget alerts only |

The `profile` condition lets the Enterprise rules be built and assigned, with effect Deny, while the Demo prod stays compliant: it runs on Burstable PostgreSQL, which cannot be zone-redundant, and is a promotion target rather than a production copy. The rules are real policy code, exercised by Conftest tests against sample plans (both compliant and non-compliant) and by Azure Policy assignments at mg-prod — but with Guard 4 rejecting the tag at the Demo subscription, they never match a Demo plan and are never fired by a real Enterprise apply in this project. See [Enterprise claims and their proof](11-security.md#enterprise-claims-and-their-proof) for the project's full "validated, never deployed" vocabulary; Conftest applies the same condition on the plan (see [Testing](07-testing.md)).

**Single-subscription demo:** the hierarchy is created as shown, but only one subscription exists and it sits under mg-landingzones. Policies written for mg-prod are assigned at the scope of the prod resource groups instead. The assignment scope is a Terraform variable, so the same code applies at management-group scope in an enterprise.

**State account exemption:** GitHub-hosted runners and the engineer's machine reach the Terraform state account over its public endpoint, with shared keys disabled and Entra ID as the only authentication. That breaks the "deny public network access" rule on purpose, so the account gets a policy exemption with a reason and an expiry date, recorded in an ADR. The first-time ordering (exemption and rule created together, state account created before the rule exists) is described in [`bootstrap.md`](bootstrap.md).

**Policy propagation delay:** Azure Policy takes **5–30 minutes** to take effect after an assignment is created. A session that applies a stack during that window would see "no deny" and misread it as "compliant". Two things handle this:

- `_global/governance` is applied once in phase 2 and then survives every teardown, so the wait is paid once in the whole project, not every session.
- Phase 2 ends with `scripts/smoke/wait-for-policy.sh`: it creates a deliberately non-compliant resource in `rg-ci-test` and polls for the Policy deny or an Activity Log `PolicyEvaluationDetails` event, with a 30-minute timeout. Phase 2 is not released until it passes. The same script is re-run after any later governance edit, before any dependent apply.

Normal sessions after phase 2 do not pay this wait. See [`bootstrap.md`](bootstrap.md) for the full order on a fresh tenant.

## Must-have components

| Component | What gets built | Interview question it answers |
| --- | --- | --- |
| Management groups and Azure Policy | The hierarchy above, policy initiatives per level, exemptions with expiry, compliance view in the portal; all in `_global/governance` | "How do you stop teams from creating public resources?" |
| Governance as Terraform | The same toolchain, tests and Conftest checks as the rest of the platform; CI plans it with a read-only identity, the engineer applies it. An ADR records why Terraform and not Bicep here, and when Bicep or Azure Verified Modules for Bicep would be the better choice (an Azure-only team, day-zero support for new resource types) | "Terraform or Bicep: when do you use which?" |
| Access model with PIM | Entra groups per role; PIM-eligible Owner and Contributor with approval and time limits, approved by a second admin identity, because a requester can never approve their own activation; Azure RBAC for Kubernetes; AKS local accounts disabled; two break-glass accounts with permanent roles. PIM and Conditional Access need Entra ID P2; the licence plan and safe fallback are in [Security](11-security.md) | "Who can get admin rights on prod, and how?" |
| GitHub Actions with OIDC | PR checks on every pull request (`terragrunt hcl fmt --check`, `fmt`, `validate`, `tflint`, `checkov`, `terraform test` for changed modules, `terragrunt plan` on the changed stacks against Azure, and Conftest on those plans); integration tests on module version tags; smoke tests after every apply; a separate apply workflow for prod running through a GitHub environment — **Enterprise:** required reviewers on the prod environment; **Demo:** none, one engineer owns the platform end to end, see [ADR 0002](../adr/0002-prod-approval-gate.md); federated credentials, no stored secrets; jobs that need a private network on the hub runner (see [Deployment Workflow](08-deployment-workflow.md)) | "How do you deploy infrastructure safely to prod?" |
| Hybrid DNS and egress | Demo: privatelink zones, including the AKS API zone, linked to every VNet; a NAT Gateway per VNet. Enterprise (documented): DNS Private Resolver in the hub with conditional forwarders both ways; route tables sending `0.0.0.0/0` to Azure Firewall with AKS `outboundType: userDefinedRouting` | "How does on-prem resolve a private endpoint?" |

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
  - `sku_tier = "Free"` in Demo, `"Standard"` in Enterprise; profile-driven.
  - `outbound_type` — profile-driven (`userAssignedNATGateway` in Demo, `userDefinedRouting` in Enterprise).
  - Node pools: `enable_host_encryption = true` and `enable_node_public_ip = false` on every pool; `ssh_access = "Disabled"` (see [Security](11-security.md) phase 3).

  The module's `tests/` covers each input with a negative test (per the definition of done in [Testing](07-testing.md)).
- **Paired-region disaster recovery (Enterprise):** geo-redundant PostgreSQL backups, ACR geo-replication, a second Front Door origin, and a written recovery target and runbook for losing the region. Strategy, region choice and phases are in [Storage, Backup and DR](13-storage-backup-dr.md); in this project regional DR is documented, not built or drilled.
- **Defender for Containers:** switched on by the `defender` flag; security score and AKS findings reviewed in the weekly operations check.
- **Azure-native monitoring for Azure resources:** diagnostic settings to the persistent Log Analytics workspace with cheap log plans and a daily cap, Azure Monitor alerts on PaaS metrics, Service Health and Resource Health, and a readiness alert on the management cluster. VNet flow logs with Traffic Analytics are Enterprise. Kubernetes stays on the self-hosted stack; Azure Managed Grafana is the target for one view of both. See [Observability](12-observability.md).
- **Cost governance:** tags enforced and inherited by policy, budgets per environment, cost exports to persistent Blob Storage, Kubernetes cost allocation, Azure Advisor reviews; reservations and savings plans only for resources that run all year, which in this project means none (see FinOps in [Cost Estimate](14-cost-estimate.md)).

**Build first:** management groups and policy, then PIM and Azure RBAC for AKS. They are cheap to run and asked about most.

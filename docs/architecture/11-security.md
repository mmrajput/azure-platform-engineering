# Security

*Owner: Mahmood Rajput · Status: planned · ADRs: [0002](../adr/0002-prod-approval-gate.md), [0003](../adr/0003-persistent-key-vault.md), [0005](../adr/0005-secrets-delivery-csi-not-eso.md), [0006](../adr/0006-acr-session-scoped-ghcr-upstream.md), [0007](../adr/0007-saleor-postgresql-password-auth.md) · Requirements: CR-01, CR-04, CR-06, CR-07, OR-04*

Defense in depth across Azure and Kubernetes: each layer assumes the one outside it can fail. The design is strong on prevention (identity, network isolation, policy, supply chain); detection gaps, license requirements and accepted risks are recorded here.

Related files: [Threat Model](22-threat-model.md) for the STRIDE register, trust-boundary map and accepted-risk rationale; [Governance](04-governance-enterprise-layer.md) for management groups, policy and the access model; [Workload Contract](10-workload-contract.md) for what workloads must provide; [Deployment Workflow](08-deployment-workflow.md) for GitHub and ArgoCD; [Observability](12-observability.md) for the alerting engines.

## Licenses and subscriptions

Two separate purchases, billed separately:

| What | Pays for | Bought in |
| --- | --- | --- |
| Azure subscription (Pay-As-You-Go) | Azure resources | Azure portal; billed by usage |
| Microsoft Entra ID P2 license | PIM, Conditional Access, risk-based policies, Entra sign-in logs in Log Analytics | Microsoft 365 admin center or Entra admin center → Billing → Licenses; billed per user |

Pay-As-You-Go does not include Entra ID P2.

| License | US list price per user per month | Unlocks |
| --- | --- | --- |
| Entra ID Free | $0 | Security defaults (MFA for everyone), RBAC |
| Entra ID P1 | $6 | Conditional Access, sign-in and audit logs exported to Log Analytics |
| Entra ID P2 | $9 | Everything in P1, plus PIM and risk-based Conditional Access |
| Entra ID Governance | $7, requires P1 | PIM and access reviews; $13 with P1, so more than P2 here |

Prices are list prices for an annual commitment, checked November 2026; check the euro price and monthly-commitment options when buying. Licenses are per account, not per person. Break-glass accounts are excluded from Conditional Access and hold permanent roles, so they normally need no license.

### Plan for this project

1. **Phase 1b:** the subscription is Pay-As-You-Go from the start (the sandbox region follows from this, see [ADR 0016](../adr/0016-sandbox-region-sweden-central.md)). `_global/foundation` creates **permanent** resource-group-scoped role assignments for the engineer (Owner on each `rg-*`) and both break-glass accounts (permanent Global Administrator at the root management group, permanent Owner on `rg-*`). **These are the fallback and must be proven to work before the P2 trial starts** (see step 2). Phases 1a–2 deploy almost nothing that costs money. Pay-As-You-Go has no spending limit, so the €500 cap rests on the budget alert and the policy guard, not on Azure stopping spend (see [Cost Estimate](14-cost-estimate.md)).
2. **End of phase 1b — fallback test (before the trial starts):** run `terragrunt apply` on a disposable change in `rg-ci-test` using the engineer's normal sign-in (no PIM activation). It must succeed. Record as "Entra P2 fallback verified on \<date\>" in `docs/dr/results.md`. The trial can be started only once per tenant; proving the fallback must not depend on activating it.
3. **Phase 2:** start the free Entra ID P2 trial at the beginning of the phase (one per tenant). Build PIM (needs `adm-approver` — nobody can approve their own activation), Conditional Access and the security alerts requiring sign-in logs. PIM-eligible assignments are added at management-group scope on top of the permanent phase 1b assignments.
4. **Before the trial ends,** decide: buy P2 for the admin and approver accounts (about $18 a month), or fall back to the free tier. The fallback is already proven (step 2). To fall back safely:
   - the two break-glass accounts keep their permanent assignments; nothing to change
   - PIM-eligible assignments are removed; the permanent resource-group-scoped assignments from phase 1b continue to work
   - Conditional Access policies are switched off by hand (they are not disabled automatically when the license expires), then security defaults are switched on again
   - an ADR records that PIM and Conditional Access are the enterprise design, demonstrated during the trial

## Security layers in Azure

| Layer | Protects against | Controls in this design |
| --- | --- | --- |
| Identity | Stolen passwords, standing admin rights, secrets in code | Entra ID with MFA; Conditional Access and PIM (P2); managed identities and workload identity federation; GitHub OIDC with no stored secrets; a Reader-only identity for Claude Code; two break-glass accounts |
| Governance | Insecure resources, mistakes spreading | Management groups; Azure Policy deny and audit per level, with exemptions recorded and expiring; RBAC scoped to resource groups; delete locks on prod data; all of it in the persistent layer |
| Network | Internet exposure, lateral movement, exfiltration | Hub and spoke; NSGs; NAT Gateway for egress; private endpoints with public network access disabled; private AKS API. Enterprise Edition components: Azure Firewall for egress, Front Door Premium with WAF |
| Data | Data read at rest or in transit, deletion, ransomware | Platform encryption at rest; TLS; Key Vault in the persistent layer with 90-day soft delete and purge protection on in both Base Edition and Enterprise Edition (see [ADR 0003](../adr/0003-persistent-key-vault.md)); PostgreSQL point-in-time restore; Azure Backup for AKS; hardened Terraform state |
| Workload | Vulnerable or misconfigured compute | Defender for Cloud: free foundational CSPM always, Defender for Containers in sessions that switch on the `defender` flag |
| Detection and response | Attacks that get through | Activity Log and Entra logs in the persistent Log Analytics workspace; Defender alerts; security alert rules in Azure Monitor that work between sessions; a security incident runbook |

## Security layers in Kubernetes

The 4C model: Cloud, Cluster, Container, Code, each inside the one before.

| Layer | Protects against | Controls in this design |
| --- | --- | --- |
| Cluster access | Anyone reaching or controlling the API server | Private API server; Entra ID with Azure RBAC for Kubernetes; local accounts disabled; SSH to nodes disabled; automatic upgrades |
| Admission | Insecure or untrusted workloads being created | Azure Policy add-on (baseline from the moment the cluster exists, images from ACR only, no privileged containers, Pod Security Standards); Kyverno with "restricted" plus extra rules, allowed registry, and — **for workload namespaces only** — signature and attestation checks (platform namespaces require ACR + digest, upstream images are not re-signed by our pipeline; scope split in [Deployment Workflow](08-deployment-workflow.md) — Kyverno enforcement scope) |
| Network | A compromised pod reaching everything | Default-deny NetworkPolicy in every namespace, enforced by Cilium at L3/L4 (`networking.k8s.io/v1`); egress only through the NAT Gateway (Azure Firewall when that Enterprise Edition component is added). **No L7 or FQDN policies in-cluster:** the managed Azure CNI powered by Cilium does not expose those, see [Overview](01-overview.md) — Cilium on AKS; L7 controls sit at AGC and Kyverno, and FQDN egress is handled by Azure Firewall when added |
| Workload | A container taking over its node | Non-root, all capabilities dropped, seccomp `RuntimeDefault` (all part of "restricted"); plus a read-only root filesystem and resource limits |
| Identity and secrets | Stolen credentials, over-privileged pods | Workload Identity per application; no automatically mounted ServiceAccount tokens; secrets from Key Vault through the Secrets Store CSI driver (not External Secrets Operator — see [ADR 0005](../adr/0005-secrets-delivery-csi-not-eso.md)); Entra ID sign-in to PostgreSQL and Redis where the workload supports it |
| Supply chain | Malicious or vulnerable images | Every image from ACR by digest (Azure Policy); workload images additionally verified by Kyverno for keyless Cosign signature, SBOM and build-provenance attestation; platform images are mirrored by digest only. Scope split in [Deployment Workflow](08-deployment-workflow.md) — Kyverno enforcement scope |
| Runtime detection | Shells, crypto miners, unexpected processes | Defender for Containers runtime sensor in live sessions |
| GitOps control plane | ArgoCD used to deploy anything anywhere | Entra ID SSO, local admin disabled, AppProjects restricting repositories and destinations, no ingress, management cluster as the most protected system |

## Three attack paths

```mermaid
flowchart LR
    subgraph TRAFFIC[Shopper traffic]
        direction LR
        T1[Front Door<br/>WAF, bot rules · Enterprise Edition] --> T2[App Gateway for Containers<br/>TLS, Front Door ID only] --> T3[Workload pod<br/>default deny, non-root] --> T4[PostgreSQL, Key Vault<br/>private endpoints, Entra auth]
    end
    subgraph ADMIN[Admin access]
        direction LR
        A1[Entra ID<br/>MFA, Conditional Access] --> A2[PIM<br/>time-limited, approved] --> A3[Bastion tunnel or command invoke<br/>no public SSH] --> A4[Private AKS API<br/>Azure RBAC]
    end
    subgraph CODE[Code to cluster]
        direction LR
        C1[Pull request<br/>CODEOWNERS, review] --> C2[GitHub Actions<br/>scoped OIDC, scans] --> C3[ACR<br/>signed, SBOM, provenance] --> C4[Kyverno<br/>verifies at admission]
    end

    classDef az fill:#e6f1fb,stroke:#185fa5
    classDef k8s fill:#e1f5ee,stroke:#0f6e56
    classDef gh fill:#f0efec,stroke:#57534e
    class T1,T2,T4,A1,A2,A3,C3 az
    class T3,A4,C4 k8s
    class C1,C2 gh
```

- **Shopper traffic** reaches AGC directly in Base Edition (accepted risk). With Front Door Premium, traffic meets the WAF first and the gateway accepts only requests carrying the Front Door ID (`X-Azure-FDID` origin lock). The workload pod may talk only to what its NetworkPolicy allows and reaches data through private endpoints with its own identity.
- **Admin access** needs MFA, a time-limited PIM role and a private path; no public SSH and no public Kubernetes API.
- **Code** reaches a cluster only as a reviewed merge, built by a workflow whose OIDC identity is scoped to one repository and one environment, as an image Kyverno verifies before it runs.

## GitHub OIDC federated credentials

Every CI job authenticates to Azure with a GitHub Actions OIDC token exchanged for one of the user-assigned managed identities below. No client secrets exist. Each environment has two identities, one for apply and destroy and one for plan ([ADR 0020](../adr/0020-github-settings-as-code.md)), each with a small set of federated credentials; subjects always name the GitHub environment (`environment:<name>`) so the workflow must declare the matching `environment:` block or GitHub does not issue the token.

| Identity | Federated credential subjects | Azure role | Scope | Used by |
| --- | --- | --- | --- | --- |
| `mi-ci-hub` | `repo:<owner>/<repo>:environment:apply-hub`; `…:environment:destroy-hub` | Contributor | `rg-hub-*` resource groups | `hub/network`, `hub/shared-services`, `hub/mgmt-cluster`, `hub/alerts` apply and destroy workflows |
| `mi-ci-hub-plan` | `…:environment:plan-hub` | Reader · Storage Blob Data Reader on `tfstate-hub` | `rg-hub-*` resource groups | Hub plan jobs, run with `-lock=false` ([ADR 0020](../adr/0020-github-settings-as-code.md)) |
| `mi-ci-dev` | `…:environment:apply-dev`; `…:environment:destroy-dev` | Contributor | `rg-dev-*` resource groups | `dev/*` apply and destroy workflows |
| `mi-ci-dev-plan` | `…:environment:plan-dev` | Reader · Storage Blob Data Reader on `tfstate-dev` | `rg-dev-*` resource groups | `dev/*` plan jobs |
| `mi-ci-prod` | `…:environment:apply-prod`; `…:environment:destroy-prod` | Contributor | `rg-prod-*` resource groups | `prod/*` apply and destroy workflows. `apply-prod` and `destroy-prod` run through the GitHub environment, but **the environment has no required reviewers and no wait timer in this project** — one engineer owns the platform end to end, so the PR review on `main` is the one real checkpoint. Required reviewers come back on at the first team member (see [ADR 0002](../adr/0002-prod-approval-gate.md)) |
| `mi-ci-prod-plan` | `…:environment:plan-prod` | Reader · Storage Blob Data Reader on `tfstate-prod` | `rg-prod-*` resource groups | `prod/*` plan jobs |
| `mi-ci-integration` | `…:environment:integration-tests` | Contributor | `rg-ci-test` only | `terraform test` with `command = apply` on a module version tag ([`07-testing.md`](07-testing.md)) |
| `mi-ci-release` | `…:environment:release-images` | AcrPush (for the session-scoped ACR, during `release-images`) · plus `sigstore` keyless signing via GitHub OIDC (no Azure role needed) | ACR resource (session-scoped) | `release-images` workflow: Trivy, Syft, Cosign, push to ACR, open the digest-bump PR |
| `mi-ci-leftover` | `…:environment:leftover-resources` | Cost Management Reader · Reader | `rg-hub-*`, `rg-dev-*`, `rg-prod-*`, `_global` resource groups | Scheduled evening workflow that lists any resource outside the persistent layer and appends the previous session's cost to `docs/cost/sessions.md` ([`14-cost-estimate.md`](14-cost-estimate.md)) |
| `sp-claude-reader` | *(none — Claude Code signs in with a certificate, not via OIDC; see [Claude Code Setup](18-claude-code-setup.md))* | Reader · Cost Management Reader · Azure Kubernetes Service RBAC Reader on the dev cluster (phase 3+) | **`rg-hub-*`, `rg-dev-*`, `rg-prod-*`, `_global/*` resource groups only** — never at subscription scope | Claude Code's read-only `az` and `kubectl` calls |

**Workload identities** (not for CI) are listed per workload in [`10-workload-contract.md`](10-workload-contract.md). They have one federated credential each, subject `system:serviceaccount:<namespace>:<serviceaccount>`, and are created by Terragrunt in the spoke's `argocd-registration` stack.

### Limits and non-concerns

- **Microsoft caps federated credentials per identity at 20.** The design uses at most two credentials per CI identity (`apply` and `destroy` on `mi-ci-<env>`, one `plan` on `mi-ci-<env>-plan`), well under the limit. Adding QA and data environments as Enterprise Edition components adds identities, not credentials per identity, so the limit stays out of reach.
- **GitHub private-repo environment soft-limit (~5 environments) does not apply.** This repository is public, so GitHub allows unlimited environments and no GitHub Pro license is needed.
- **Every subject matches a workflow that declares `environment:` with the same name.** A workflow missing the `environment:` block fails the token exchange with a 400 `AADSTS700016` from the exact subject mismatch; the CI templates in `.github/workflows/` carry a `concurrency:` group named after the environment so a forgotten block fails obviously.
- **`sp-claude-reader` is never at subscription scope.** Both the Reader and Cost Management Reader role assignments are at individual resource-group scope, so Claude Code cannot enumerate unrelated resources in the engineer's personal subscription.

## Secrets catalog

Every secret the platform depends on is inventoried in `scripts/bootstrap/secrets.yaml` (created in phase 1b); that file is the source of truth, reviewable in PRs, greppable for new workloads. The design is in [ADR 0003 — Key Vault in the persistent layer](../adr/0003-persistent-key-vault.md).

Two kinds of entry:

- **Platform-generated** (no `external` field) — `scripts/bootstrap/seed-vault.sh` generates `openssl rand -base64 32` and sets the secret if it is absent in the named vault; idempotent on every later run. The random value never lands in Terraform state. Rotation: `seed-vault.sh --rotate <name>` writes a new version. Downstream propagation is per-consumer (Secrets Store CSI driver poll plus a pod restart for workload-read secrets; a `terragrunt apply` on the `postgres` stack for the PostgreSQL admin password).
- **External** (`external: true`) — `seed-vault.sh` does not touch these; the engineer runs `az keyvault secret set` by hand once per vault lifetime, with the source noted in the YAML comment. Rotation is a repeat of the same command. The dependent pod fails loudly at startup with "secret not found" from the CSI driver if the secret is absent, so a missing value is impossible to miss.

Key Vault supports multiple versions per secret; rotation always writes a new `latest` version and the platform never deletes secrets (purge protection reserves the name for 90 days anyway). On compromise, disable the old version: `az keyvault secret set-attributes --name <s> --version <old-id> --enabled false`. Every `SecretSet` call lands in the persistent Log Analytics workspace through the diagnostic settings in `_global/monitoring`; the audit trail is the KV log.

## Posture

| Layer | Rating | Main reason |
| --- | --- | --- |
| Identity | Strong, while licensed | PIM and Conditional Access need Entra ID P2; the fallback plan above keeps it safe without them |
| Governance | Strong | Policy at every management group level, scope variable for the single subscription, built once in the persistent layer |
| Network | Partial in Base Edition; strengthened when Enterprise Edition components are added | Base Edition uses NAT Gateways, so outbound traffic is not filtered, and has no WAF in front of the gateway. Azure Firewall and Front Door Premium are Enterprise Edition components that change this. |
| Data | Strong | Hardened state, passwordless databases where possible. Customer-managed keys are an accepted risk in Base Edition (see below); encryption at host is enabled per ADR 0015 |
| Supply chain | Strong | Mirrored images by digest; keyless signing with SBOM and provenance |
| Kubernetes workloads | Strong | Default deny and Pod Security Standards "restricted" made explicit |
| Detection and response | Basic | Security alerts and a runbook; no SIEM, accepted in Base Edition. Microsoft Sentinel is an Enterprise Edition component |

## Gaps closed, by phase

| Phase | Item | Implemented in |
| --- | --- | --- |
| 1 | **Harden the Terraform state.** Shared key access disabled (Entra ID only), blob versioning and soft delete, delete lock, data access only for the CI identities and the engineer. GitHub-hosted runners and the engineer's machine reach it over a public endpoint with Entra-only authentication; the policy exemption for that is created in the same apply as the "deny public network access" rule in phase 2 (see [`bootstrap.md`](bootstrap.md)) and recorded in an ADR drafted then | `terraform/bootstrap/` |
| 1 | **Harden GitHub.** OIDC federated credentials scoped to the exact subject (`repo:<owner>/<repo>:environment:<env>`) — see the full credential list in the "GitHub OIDC federated credentials" table below; workflow `permissions:` least privilege; third-party actions pinned to a commit SHA; no `pull_request_target`; CODEOWNERS on `terraform/`, `gitops/`, `policy/` and `.github/`; secret scanning with push protection; Dependabot for alerts and security updates only (version-update PRs disabled in `.github/dependabot.yml` to avoid duplicating Renovate); Renovate for version updates (Terraform, Terragrunt, GitHub Actions, Helm charts in ArgoCD manifests, images.lock digests), set up in phase 1a; no subscription IDs committed | `.github/`, repository settings |
| 1 | **Limit Claude Code** to a Reader identity with no data-plane roles, a separate Azure CLI configuration and the permission rules and hooks in [Claude Code Setup](18-claude-code-setup.md) | `_global/foundation`, `.claude/` |
| 2 | **Identity on the license plan above:** Entra ID P2 trial, PIM with an approver identity, Conditional Access, break-glass accounts with permanent roles | `_global/governance`, Entra admin center |
| 2 | **Defender for Cloud foundational CSPM** (free) with the Microsoft cloud security benchmark, reviewed in the weekly operations check | `_global/governance` |
| 2 | **Security alerts** in Azure Monitor, working between sessions: role assignment created outside a CI identity (Activity Log, free); break-glass account sign-in and Conditional Access changes (Entra logs, needs P1 or P2) | `_global/monitoring` |
| 3 | **Harden ArgoCD and the management cluster.** Entra ID SSO, local admin disabled, no ingress, AppProjects that separate platform add-ons from workloads and restrict each to its repositories, clusters and namespaces; no workloads on the management cluster; fewest users. The spoke cluster registration (see [Deployment Workflow](08-deployment-workflow.md)) assigns ArgoCD `Azure Kubernetes Service RBAC Cluster Admin` on each spoke cluster — the minimum required to create namespaces and CRDs; this is intentional, scoped to the cluster resource only (not the management group), and cannot currently be narrowed further | `gitops/root/` |
| 3 | **Nodes:** SSH access disabled on every node pool | `terraform/modules/aks` |
| 3 | **Images from ACR only,** copied by digest from the persistent ghcr.io canonical store (signed, attested; see [ADR 0006](../adr/0006-acr-session-scoped-ghcr-upstream.md)), so the registry policy holds from the first pod and no Docker Hub pull happens per session | `hub/shared-services`, `gitops/images.lock` |
| 4 | **Default-deny network policies.** Every namespace gets a NetworkPolicy denying all ingress and egress, then explicit allows. A Kyverno rule refuses a namespace without one | `gitops/addons/kyverno/` |
| 4 | **Pod Security Standards "restricted" plus extra rules** enforced by Kyverno: the restricted profile (non-root, all capabilities dropped, seccomp `RuntimeDefault`, no privilege escalation), plus a read-only root filesystem and `automountServiceAccountToken: false`. Exceptions in Git, each with a reason; the Alloy DaemonSet needs a hostPath exception to read node logs | `gitops/addons/kyverno/` |
| 4 | **Passwordless data access, where the driver supports it.** PostgreSQL Flexible Server (and Azure Managed Redis when that Enterprise Edition component is added) with Entra ID authentication through Workload Identity is the platform default. Any exception is recorded in an ADR. Saleor is the one recorded exception today ([ADR 0007](../adr/0007-saleor-postgresql-password-auth.md)) because psycopg has no first-class AAD token refresh | `terraform/modules/postgres` |
| 4 | **SBOM and provenance.** The `release-images` workflow gives each image an SBOM (Syft) and a build provenance attestation, signed keyless with Cosign; Kyverno requires both for workload namespaces | `.github/workflows/`, Kyverno policies |
| 6 | **Runtime detection.** Defender for Containers, including its runtime sensor, switched on for sessions that demonstrate it | `defender` flag |
| 6 | **More security alerts:** Key Vault access denied, policy compliance dropping, Defender high-severity findings | `_global/monitoring`, `hub/alerts` |
| 6 | **Security incident runbook:** contain (revoke tokens, disable the identity, isolate the namespace), investigate (Activity Log, Entra logs, Loki), recover, postmortem | `docs/runbooks/` |
| 7 | **Guard the remediation agent against prompt injection.** Logs contain attacker-controlled text, such as request paths and user agents. The agent's proposed actions are checked by a policy outside the model (OPA) against the allow-list in [Automated Remediation](16-automated-remediation.md), and never derived from log content alone | Agent configuration |

## GitHub repository settings

Configured manually on 2026-12-09; will be managed as code with the Terraform GitHub provider in phase 1b.

- Private vulnerability reporting: enabled
- Dependency graph: enabled
- Dependabot alerts and malware alerts: enabled
- Dependabot security updates and grouped security updates: enabled
- Secret scanning with push protection: enabled
- CodeQL default setup with Copilot Autofix: enabled (suggestions only)
- AI scan and agentic autofix: off
- Release immutability: enabled on 2026-12-24 (a published release and its tag cannot be moved, changed or deleted)

Ruleset on `main` (checked with `gh ruleset check main` on 2026-12-24): no force push or deletion. Required status checks (`check`, `lint`) with `enforce_admins` come from classic branch protection, set by [`setup-branch-protection.sh`](../../scripts/setup-branch-protection.sh). The branch does not have to be up to date, and code-scanning results do not block a merge. No rule requires a pull request; that is an accepted risk (see below).

### Renovate merge policy

Review Renovate PRs once at the end of each phase, not continuously.

| Update type | Action |
| --- | --- |
| Patch | Merge if CI passes — no further review needed |
| Minor | Merge if CI passes — skim the changelog for surprises |
| Major | Park it — open a task on the next phase's backlog |
| Image digest | Merge if CI passes — always, same tag means a patch from upstream |

Never merge a major Terraform provider bump mid-phase; it can shift the plan diff under active infrastructure work. Major updates get their own backlog item so they are planned, not rushed.

### PR review policy

Base Edition (one engineer, CON-04): every change goes through a PR with green checks and a self-review; Claude Code never merges. A required approval from a second CODEOWNER applies once the team has two engineers.

## Base Edition and Enterprise Edition security claims

Three categories of claim with different provability, written here so no doc says more than it can show:

| Claim | How it is proved today | What this project does not prove |
| --- | --- | --- |
| Base Edition module logic (input validation, resource shape, policy condition matches) | `terraform test` with `mock_provider "azurerm"` on every PR; Conftest against plan policy rules | That Azure accepts the apply — quotas, SKU availability, service limits are not exercised |
| Base Edition module seams for Enterprise Edition components (subnet reservations, `outbound_type`, `firewall_private_ip`, `origin_lock` inputs, `ddos_protection_plan_id`, per-env subscription variables) | Seam tests in every Base Edition module with Enterprise Edition values, per [Testing](07-testing.md) | That the seam holds in a real Azure apply with an Enterprise Edition module attached |
| Prod-grade policy rules (zone-redundant SKUs, geo-backup, 35-day retention, `require-*` rules) | Conftest tests with both compliant and non-compliant sample plans; Azure Policy at prod resource group scope in Base Edition: effect **Deny** for the PostgreSQL rules ([ADR 0021](../adr/0021-prod-postgresql-general-purpose.md)) and the prod storage zone-redundancy rule ([ADR 0022](../adr/0022-prod-media-zone-redundant-storage.md)), **Audit** for the others | That the other rules fire in Azure against an upgraded environment — this is validated when the environment's `settings` adopt the requirement and the policy effect is switched to Deny |
| Enterprise Edition component interaction (Firewall UDR, Front Door origin lock, DDoS plan, DNS Private Resolver) | Interface validated by seam tests in Base Edition; integration built per customer requirement | That the components apply correctly in Azure — no Enterprise Edition stacks exist in this project |
| Regional DR (second hub, second prod, ACR geo-replication, Front Door failover) | Module interface spec and runbook in [Enterprise Components](enterprise-components.md); the RTO/RPO is not drilled | The RTO/RPO — regional DR is marked "not tested" in `docs/dr/results.md` |
| Zone-redundant HA on PostgreSQL | Module inputs with validation; upgrade-value tests prove the plan is valid; the forced failover test in a prod session ([Storage, Backup and DR](13-storage-backup-dr.md)) | The failover behavior until that test has run — it is planned, and is recorded in `docs/dr/results.md` when done |

The docs say **"interface validated by seam tests in Base Edition; integration built per customer requirement"** for Enterprise Edition components; **"deployed and validated"** for Base Edition components; and **"not tested"** in `docs/dr/results.md` for DR and zone-failover scenarios that cannot be drilled inside the Base Edition budget.

## Enterprise Edition controls not built in Base Edition (accepted risks)

| Control not built | Why accepted | What a regulated customer would get |
| --- | --- | --- |
| Customer-managed keys (PostgreSQL, Storage, disks) and the KMS plugin for etcd | Platform-managed keys suffice in Base Edition | Keys in Key Vault, rotated, with access logged (BaFin, health data) |
| Encryption at host for AKS nodes | Resolved by [ADR 0015](../adr/0015-aks-encryption-at-host.md) (Accepted 2026-12-09): enabled on every node pool from the first cluster in phase 3. This row is removed when the AKS module applies it. | Enabled on every node pool |
| Telemetry flowing between management and spoke clusters (TB-11) may carry personal data in log payloads, traces or metrics labels | Log content is not filtered at the cluster boundary; filtering would be costly and require workload changes; Base Edition holds no production customer data (CON-06) | DSGVO-compliant log pipeline with PII scrubbing at the spoke before export |
| mTLS between services | Default-deny network policy and private networking cover Base Edition | Cilium mutual authentication or a service mesh |
| L7 and FQDN NetworkPolicies, Hubble flow observability | Managed Azure CNI powered by Cilium does not expose any of them, and Microsoft-managed Cilium is the chosen CNI in both Base Edition and Enterprise Edition so the gap is permanent | L3/L4 NetworkPolicy from managed Cilium stays; FQDN egress is enforced by Azure Firewall application rules when that Enterprise Edition component is added; L7 controls sit at Application Gateway for Containers and Kyverno at admission; Hubble-style flow observability is accepted as not available (Azure Firewall logs and VNet flow logs provide the Azure-side equivalent) |
| Microsoft Sentinel | Real SIEM cost; Defender plus targeted alerts is proportionate in Base Edition | Sentinel with Entra, Activity Log, Defender and firewall connectors. **Regulated customers:** Sentinel is a floor for BaFin-regulated firms (Art. 25a KWG / DORA Art. 11 ICT risk), KRITIS/NIS2 operators, and healthcare under DiGA/KHZG. Add it via the [Sentinel Enterprise Edition component](enterprise-components.md#microsoft-sentinel-hub) when any of these regimes apply. |
| DDoS Network Protection | Expensive; Front Door's built-in protection would cover the public entry point when that Enterprise Edition component is added | Enabled on the hub VNet |
| Egress filtering, WAF and origin lock | NAT Gateways allow all outbound traffic and the gateway is public without Front Door; the Enterprise Edition components (Azure Firewall, Front Door Premium) add these when a customer needs them | Firewall and WAF in every environment |
| Public endpoint on the Terraform state account | Needed by GitHub-hosted runners and the engineer; Entra-only authentication, a policy exemption with expiry, and data access for named identities only | State account behind a private endpoint, reached only from self-hosted runners |
| Break-glass accounts excluded from Conditional Access | Break-glass accounts hold permanent Global Administrator and Owner roles and are excluded from Conditional Access by design; they are the last-resort admin path when PIM or Conditional Access is unavailable; a sole engineer cannot approve their own PIM activation in an emergency | Dedicated Log Analytics alert fires on any break-glass sign-in; both accounts are excluded from every Conditional Access policy but monitored at all times. Enterprise Edition: a Privileged Access Workstation policy or additional Conditional Access conditions can further restrict break-glass use. |
| No approval gate on Azure DevOps MCP work-item writes | Work items are outside the security boundary; a false or misleading entry causes no data loss or privilege escalation and can be corrected by an engineer; L1 likelihood, I1 impact | Restrict DevOps MCP token to a named service identity with limited board scope in a later operations review (phase 6) |
| Pull request required before merging on `main` | One engineer (CON-04). Required status checks with `enforce_admins` already reject a direct push: the check workflows run only on pull requests, so a commit pushed straight to `main` has no passing checks. Claude Code cannot merge (deny rule). Accepted by the engineer on 2026-12-24 | A ruleset that requires a pull request with an approval from a second CODEOWNER (see [PR review policy](#pr-review-policy)) |
| BSI IT-Grundschutz mapping (certification) | Not required for Base Edition | One page mapping controls to modules, with Defender's compliance view as evidence; see "Compliance mapping" below |

## Compliance mapping (informational, no certification claim)

**No certification is claimed.** The table maps the three frameworks German customers most commonly ask about to the platform controls that satisfy each clause; Defender for Cloud's regulatory-compliance dashboard emits most of the Microsoft-side evidence automatically.

| Framework | Clause area | Platform control |
| --- | --- | --- |
| **DSGVO (GDPR)** | Art. 5(1)(f) — integrity and confidentiality | Private endpoints on every PaaS service, Entra-only auth on state, TLS 1.2 minimum, default-deny NetworkPolicy, Kyverno at admission |
| | Art. 25 — data protection by design and by default | Workload Identity (no stored secrets), Secrets Store CSI driver, platform-managed keys in Base Edition (CMK is an accepted risk; the Enterprise Edition upgrade is in the table above) |
| | Art. 30 — records of processing activities | Activity Log in the persistent Log Analytics workspace, retention per audit calendar, tag-based ownership |
| | Art. 32 — restore after an incident | Timed restores in `docs/dr/results.md`, PITR on PostgreSQL, Blob versioning + soft delete, see [Storage, Backup and DR](13-storage-backup-dr.md) |
| | Art. 33 — breach notification | Security alerts in Azure Monitor (role assignments outside CI, break-glass sign-in, Conditional Access changes, Key Vault access denied) route to the receivers in [Observability](12-observability.md) |
| | Art. 44–49 — third-country transfers | West Europe + North Europe primary + DR; data stays in the EU |
| **ISO 27001 (A controls, 2022 edition)** | A.5.15 Access control | Entra ID with MFA, PIM, Azure RBAC for Kubernetes, local accounts disabled |
| | A.5.23 Information security for cloud services | Management groups, Azure Policy at mg level, break-glass accounts, provider under a signed DPA |
| | A.5.25 Assessment of information security events | Defender for Cloud CSPM + Defender for Containers (live sessions); runbook in `docs/runbooks/` |
| | A.5.30 ICT readiness for business continuity | The restore test session in [Storage, Backup and DR](13-storage-backup-dr.md); regional DR design |
| | A.8.2 Privileged access rights | PIM with approver, time limit, two break-glass accounts monitored |
| | A.8.9 Configuration management | Everything in Git; Azure Policy enforces; Conftest tests policy rules |
| | A.8.24 Use of cryptography | TLS 1.2 minimum; platform-managed keys in Base Edition, CMK in Enterprise Edition |
| | A.8.28 Secure coding | Supply chain: Trivy + Syft + Cosign + SLSA provenance verified by Kyverno for workload namespaces |
| **BSI IT-Grundschutz** | ISMS.1 — Security management | CLAUDE.md standing rules, ADRs for every architecture decision, review discipline (`docs/review/`) |
| | OPS.1.1.3 — Patch and change management | Auto-upgrade channel on AKS, Renovate/Dependabot on the repo, provider pin bumped by PR |
| | OPS.1.1.5 — Logging | Diagnostic settings on every Azure resource module; persistent Log Analytics; audit storage with immutability |
| | OPS.1.2.2 — Archival | Audit storage Cool → Archive lifecycle; retention per audit calendar |
| | OPS.1.2.5 — General remote maintenance | Private AKS API, Bastion for sessions that need a UI, no SSH to nodes |
| | SYS.1.5 — Virtualisation | AKS add-on policies, Pod Security Standards "restricted", default-deny NetworkPolicy |
| | SYS.4.5 — Removable media and portable storage | Out of scope for a cloud platform |
| | DER.2 — Backup | PITR, Blob versioning + soft delete, Azure Backup for AKS, restore test session |

## Rules

- No standing admin rights for daily work; PIM while licensed, resource-group-scoped roles otherwise. Break-glass accounts always hold permanent roles and are monitored.
- Every OIDC federated credential is scoped to one repository and one environment.
- Every namespace has a default-deny NetworkPolicy; every pod meets Pod Security Standards "restricted" plus the extra rules, or has a documented exception in Git.
- Workloads reach Azure data services with their managed identity; a password exists only with an ADR.
- Images run only from ACR by digest; workload images only if Kyverno verifies their signature, SBOM and provenance. Platform images are trusted by digest (upstream signatures are a later phase).
- The Terraform state account accepts Entra ID authentication only.
- ArgoCD has no local admin and no ingress, and every application belongs to an AppProject that limits where it can deploy.
- Nothing an automated agent reads decides what it does; actions pass a policy check outside the model.

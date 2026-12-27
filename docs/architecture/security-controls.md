# Security Control Register

*Owner: Mahmood Rajput · Status: planned · ADRs: [0001](../adr/0001-base-and-enterprise-editions.md), [0002](../adr/0002-prod-approval-gate.md), [0003](../adr/0003-persistent-key-vault.md), [0005](../adr/0005-secrets-delivery-csi-not-eso.md), [0006](../adr/0006-acr-session-scoped-ghcr-upstream.md), [0007](../adr/0007-saleor-postgresql-password-auth.md), [0015](../adr/0015-aks-encryption-at-host.md) · Requirements: CR-02, CR-03, CR-05*

This register lists every security control from phase 1a to phase 6, one row per control, with a link to where it lives and the evidence that proves it. It is the only place that records **build status**. The [threat model](22-threat-model.md) owns threat status and the threat text; this file links TM IDs and does not copy them. Control design is in [Security](11-security.md).

## How to read it

| Column | Meaning |
| --- | --- |
| Control | The control, named as it would be built. A row that Base Edition does not build still names the control; its status says why it is absent |
| Threats and requirements | TM IDs from the threat model, plus CR, NFR, FR, OR and CON IDs from [Requirements](00-requirements.md) |
| Phase | The phase that builds the control (`1a` to `6`). For `Accepted risk`, the phase in which the risk first exists. `—` for `Deferred` with no planned phase. `EE` for an Enterprise Edition component that has no Base Edition risk |
| Status | `Implemented`, `Planned`, `Deferred`, `Enterprise Edition only` or `Accepted risk` |
| Where | Code, document or ADR that holds the control |
| Evidence | The check that proves it: a CI job, `terraform test` run, Conftest rule, hook test or review record. "None yet" means no automated proof exists |
| Justification | Only for `Deferred` and `Accepted risk` rows: a link to the ADR or accepted-risk entry, with no copied text |

`Implemented` means the control exists in the repository or in a setting the engineer confirmed. A control that only exists in a design document is `Planned`, even when the threat model rates its threat as mitigated. The threat model rates the target state; this register shows how far the build has come.

## CI and repository

| Control | Threats and requirements | Phase | Status | Where | Evidence | Justification |
| --- | --- | --- | --- | --- | --- | --- |
| Every third-party Action pinned to a full commit SHA | TM-51 | 1a | Implemented | [`terraform.yml`](../../.github/workflows/terraform.yml), [`docs.yml`](../../.github/workflows/docs.yml), [`renovate.yml`](../../.github/workflows/renovate.yml), [`release-please.yml`](../../.github/workflows/release-please.yml) | Manual check of all `uses:` lines in the [phase 1a review](../review/2026-12-phase-1a-step-back.md); no automated check | — |
| Renovate raises SHA and image digest updates as PRs | TM-20, TM-51 | 1a | Implemented | [`renovate.json`](../../renovate.json), [`renovate.yml`](../../.github/workflows/renovate.yml) | Renovate runs; [CI runbook](../runbook/ci.md) CI-02 and CI-03 | — |
| Dependabot alerts and security updates on; version updates off | TM-51 | 1a | Implemented | [`dependabot.yml`](../../.github/dependabot.yml), [repository settings](11-security.md#github-repository-settings) | Repository settings, set by hand; none yet in code | — |
| Workflow `permissions:` set to the least needed (`contents: read`; release-please writes) | TM-16 | 1a | Implemented | [`terraform.yml`](../../.github/workflows/terraform.yml), [`docs.yml`](../../.github/workflows/docs.yml), [`renovate.yml`](../../.github/workflows/renovate.yml), [`release-please.yml`](../../.github/workflows/release-please.yml) | None yet | — |
| Required status checks on `main`, enforced for admins | TM-16, TM-46, OR-03 | 1a | Implemented | [`setup-branch-protection.sh`](../../scripts/setup-branch-protection.sh) | Engineer confirmed the live rule on 2026-12-23 ([review F5](../review/2026-12-phase-1a-step-back.md)); [CI runbook](../runbook/ci.md) CI-01 | — |
| Ruleset on `main`: no force push or deletion | TM-16, TM-46, OR-03 | 1a | Implemented | [Repository settings](11-security.md#github-repository-settings) | `gh ruleset check main`, run by the engineer on 2026-12-24 (ruleset 28696202); none yet in code | — |
| Pull request required before merging on `main` | TM-16, TM-25, TM-46, OR-03, CON-04 | 1a | Accepted risk | [Repository settings](11-security.md#github-repository-settings) | None | [Accepted risks](11-security.md#enterprise-edition-controls-not-built-in-base-edition-accepted-risks) |
| No `pull_request_target` trigger in any workflow | TM-16 | 1a | Implemented | [`terraform.yml`](../../.github/workflows/terraform.yml), [`docs.yml`](../../.github/workflows/docs.yml), [`renovate.yml`](../../.github/workflows/renovate.yml), [`release-please.yml`](../../.github/workflows/release-please.yml), [Gaps closed, by phase](11-security.md#gaps-closed-by-phase) | None yet; no check stops one being added | — |
| Engineer-only merge after green checks and a self-review; Claude Code never merges | TM-16, TM-25, TM-46, OR-03 | 1a | Implemented | [PR review policy](11-security.md#pr-review-policy), `gh pr merge` deny rule in [`settings.json`](../../.claude/settings.json) | None yet for the deny rule | — |
| `CODEOWNERS` names the engineer for every path (an ownership record, not an enforced review, because the rule sets no required reviews) | TM-16, TM-25, TM-46 | 1a | Implemented | [`CODEOWNERS`](../../.github/CODEOWNERS) | None yet | — |
| Second required reviewer on PRs | TM-16, TM-46, CON-04 | — | Deferred | [PR review policy](11-security.md#pr-review-policy) | None | [ADR 0002](../adr/0002-prod-approval-gate.md), [review F1](../review/2026-12-phase-1a-step-back.md) |
| Release-please uses its own narrow token, not the default `GITHUB_TOKEN` | TM-16 | 1a | Implemented | [`release-please.yml`](../../.github/workflows/release-please.yml), [CI runbook](../runbook/ci.md) CI-04 | First release run produced `v0.1.0-a` | — |
| Release immutability: a published release and its tag cannot be moved, changed or deleted | TM-16 | 1b | Implemented | [Repository settings](11-security.md#github-repository-settings), AB#51 | Repository setting, turned on by the engineer on 2026-12-24; none yet in code | — |
| Renovate uses its own token, with a wider scope than release-please (issues and workflows write) | TM-16 | 1a | Implemented | [`renovate.yml`](../../.github/workflows/renovate.yml), [CI runbook](../runbook/ci.md) CI-04 | Renovate runs; [CI runbook](../runbook/ci.md) CI-02 and CI-03 | — |
| Secret scanning with push protection, private vulnerability reporting and CodeQL | CR-02 | 1a | Implemented | [Repository settings](11-security.md#github-repository-settings), [`SECURITY.md`](../../SECURITY.md) | Repository settings, set by hand on 2026-12-09; none yet in code | — |
| No subscription IDs or secrets committed | CR-02, FR-04 | 1a | Implemented | [`CLAUDE.md`](../../CLAUDE.md) | Secret scanning with push protection catches secrets; no check for subscription IDs | — |
| GitHub repository settings managed as code | CR-02 | 1b | Planned | [Repository settings](11-security.md#github-repository-settings) | None yet | — |
| Static checks on Terraform: Checkov, TFLint and `terraform test` (plan only, mock provider) | CR-02 | 1a | Implemented | [`terraform.yml`](../../.github/workflows/terraform.yml) | Checkov runs on all of `terraform/`. TFLint and `terraform test` cover `terraform/modules/` only and skip until the first module exists; CI does not run the `terraform/bootstrap/` tests | — |
| Docs checks: links, tone, requirement trace | CR-02, CR-03, CR-05 | 1a | Implemented | [`docs.yml`](../../.github/workflows/docs.yml), [`check_docs.py`](../../scripts/docs/check_docs.py) | Docs workflow check | — |
| Conftest plan policies, one rule per Azure Policy with the same `edition` condition | CR-02, CR-03 | 2 | Planned | [`terraform.yml`](../../.github/workflows/terraform.yml), [Plan policy tests](07-testing.md#plan-policy-tests) | None yet: `policy/` does not exist, so `conftest verify` passes by skipping ([review F6](../review/2026-12-phase-1a-step-back.md)) | — |

## Engineering tooling

| Control | Threats and requirements | Phase | Status | Where | Evidence | Justification |
| --- | --- | --- | --- | --- | --- | --- |
| Claude Code deny list: no `terraform`, `terragrunt`, `kubectl` or `az` mutations, no `gh pr merge`, `gh api` or `gh secret` | TM-45, TM-46 | 1a | Implemented | [`settings.json`](../../.claude/settings.json), [Permissions](18-claude-code-setup.md#permissions) | None yet for the deny rules themselves | — |
| `block-prod.sh` hook blocks production commands from Claude Code | TM-29, TM-45 | 1a | Implemented | [`block-prod.sh`](../../.claude/hooks/block-prod.sh) | [`test_block_prod.sh`](../../tests/hooks/test_block_prod.sh), 40 cases, run by hand; not run in CI | — |
| Separate Azure CLI config for Claude Code (`AZURE_CONFIG_DIR`), so it never uses the engineer's sign-in | TM-45 | 1a | Implemented | [`settings.json`](../../.claude/settings.json), [Permissions](18-claude-code-setup.md#permissions) | None yet | — |
| Claude Code cannot read state files, `.env` files, kubeconfig files or its own Azure config | TM-31, TM-33, TM-45 | 1a | Implemented | [`settings.json`](../../.claude/settings.json) | None yet | — |
| `pre-pr.sh` hook runs the full check suite on `gh pr create` | TM-46 | 1a | Implemented | [`pre-pr.sh`](../../.claude/hooks/pre-pr.sh) | None yet | — |
| Review agents for Terraform, Kubernetes and security changes | TM-46 | 1a | Implemented | [`terraform-reviewer.md`](../../.claude/agents/terraform-reviewer.md), [`k8s-reviewer.md`](../../.claude/agents/k8s-reviewer.md), [`security-reviewer.md`](../../.claude/agents/security-reviewer.md) | None yet | — |
| `sp-claude-reader`: Reader and Cost Management Reader on resource groups only, no data-plane roles | TM-45 | 1b | Planned | [GitHub OIDC table](11-security.md#github-oidc-federated-credentials), [Permissions](18-claude-code-setup.md#permissions) | None yet | — |
| Approval gate on Azure DevOps MCP work-item writes | TM-47 | 1a | Accepted risk | [Azure DevOps MCP](18-claude-code-setup.md#mcp-server-and-clis) | None | [Accepted risks](11-security.md#enterprise-edition-controls-not-built-in-base-edition-accepted-risks) |

## Terraform state account

The bootstrap tests in [`bootstrap.tftest.hcl`](../../terraform/bootstrap/tests/bootstrap.tftest.hcl) run locally only; CI does not run them (see the static checks row). Each Checkov skip on the account cites its reason in [`main.tf`](../../terraform/bootstrap/main.tf).

| Control | Threats and requirements | Phase | Status | Where | Evidence | Justification |
| --- | --- | --- | --- | --- | --- | --- |
| State account access: shared key off (Entra-only auth), TLS 1.2, private containers, data access for named identities only, `CanNotDelete` lock | TM-31, TM-32 | 1a | Implemented | [`main.tf`](../../terraform/bootstrap/main.tf) | `bootstrap.tftest.hcl` (local): `shared_key_access_is_disabled`, `tls_version_is_1_2`, `containers_are_private`, `engineer_has_contributor_on_*`, `delete_lock_is_cannot_delete` | — |
| State recovery: blob versioning, 30-day blob soft delete, state locking by the `azurerm` backend | TM-32, NFR-02 | 1a | Implemented | [`main.tf`](../../terraform/bootstrap/main.tf), [`backend.tf`](../../terraform/bootstrap/backend.tf) | `bootstrap.tftest.hcl` (local): `blob_versioning_is_enabled`, `soft_delete_is_30_days`. Locking: none yet; it covers the bootstrap state, and other stacks get their backend from `root.hcl` in phase 1b | — |
| Container soft delete on state containers | TM-32 | 1b | Implemented | [`main.tf`](../../terraform/bootstrap/main.tf), [Review F2](../review/2026-12-phase-1a-step-back.md) | `terraform test` run `container_soft_delete_is_30_days`; engineer applied it and `az storage account blob-service-properties show` confirmed 30 days on 2026-12-27 (AB#57) | — |
| Private endpoint for the state account, reached only from self-hosted runners | TM-31, TM-33 | 1a | Accepted risk | [`main.tf`](../../terraform/bootstrap/main.tf) (Checkov skips `CKV2_AZURE_33`, `CKV_AZURE_59`), [Bootstrap](bootstrap.md) step B8 | None | [Accepted risks](11-security.md#enterprise-edition-controls-not-built-in-base-edition-accepted-risks) |
| Policy exemption for the state account, scoped and expiring | TM-31 | 2 | Planned | [Bootstrap](bootstrap.md) step B8, [Governance](04-governance-enterprise-layer.md) | None yet; the ADR for the exemption is not drafted | — |
| `prevent_destroy` on the state resource group and storage account | TM-32 | 1a | Implemented | [`main.tf`](../../terraform/bootstrap/main.tf) | None yet | — |

## Azure Policy and governance

| Control | Threats and requirements | Phase | Status | Where | Evidence | Justification |
| --- | --- | --- | --- | --- | --- | --- |
| Management groups, policy assignments and exemptions in Terraform | CR-02, CR-03, CR-05 | 2 | Planned | [Governance](04-governance-enterprise-layer.md), [Delivery plan](19-delivery-plan.md) | None yet | — |
| Deny public network access on Storage | TM-31, TM-43 | 2 | Planned | [Bootstrap](bootstrap.md) step B8, [Governance](04-governance-enterprise-layer.md) | None yet | — |
| Key Vault purge-protection rule | TM-13, FR-04 | 2 | Planned | [ADR 0003](../adr/0003-persistent-key-vault.md), [Delivery plan](19-delivery-plan.md) | None yet | — |
| Budget guard: Deny on named expensive SKUs and an alert at EUR 450 | CON-03 | 2 | Planned | [ADR 0001](../adr/0001-base-and-enterprise-editions.md), [Delivery plan](19-delivery-plan.md) | None yet | — |
| `edition = "base"` tag on every resource, guarded by Conftest | CR-02 | 1a | Implemented | [`main.tf`](../../terraform/bootstrap/main.tf), [ADR 0001](../adr/0001-base-and-enterprise-editions.md) | None yet; the Conftest guard comes with `policy/` in phase 2 | — |
| `prevent_destroy` on the `_global` stacks (foundation, governance, monitoring) | TM-13, TM-30 | 1b | Planned | [Persistent layer](05-iac-terragrunt.md#persistent-layer-terraformlive_global) | None yet | — |
| Defender for Cloud foundational CSPM (free) | CR-02, CR-05 | 2 | Planned | [Gaps closed, by phase](11-security.md#gaps-closed-by-phase) | None yet | — |
| Entra MFA and Conditional Access | TM-27 | 2 | Planned | [Gaps closed, by phase](11-security.md#gaps-closed-by-phase) | None yet | — |
| PIM-eligible roles with an approver identity | TM-27, TM-29 | 2 | Planned | [Gaps closed, by phase](11-security.md#gaps-closed-by-phase) | None yet | — |
| Security alerts that work between sessions: role assignment created outside a CI identity, break-glass sign-in, Conditional Access changes | TM-17, TM-27, TM-28, TM-29 | 2 | Planned | [Gaps closed, by phase](11-security.md#gaps-closed-by-phase) | None yet | — |
| Conditional Access or a Privileged Access Workstation policy on break-glass accounts | TM-28 | 2 | Accepted risk | [Security](11-security.md#security-layers-in-azure) | None | [Accepted risks](11-security.md#enterprise-edition-controls-not-built-in-base-edition-accepted-risks) |

## Identity and secrets

| Control | Threats and requirements | Phase | Status | Where | Evidence | Justification |
| --- | --- | --- | --- | --- | --- | --- |
| GitHub OIDC identities per environment, exact-subject federated credentials, Contributor on resource groups only, no role-assignment rights | TM-15, TM-16, TM-17 | 1b | Planned | [GitHub OIDC table](11-security.md#github-oidc-federated-credentials), [Subscription model](02-subscription-model.md) | None yet | — |
| Deployment-branch rule: the `apply-*` and `destroy-*` GitHub environments accept `main` only, so a workflow pushed on another branch cannot get an OIDC token | TM-15, TM-16 | 1b | Planned | [GitHub OIDC table](11-security.md#github-oidc-federated-credentials) | None yet | — |
| Required reviewers on the `apply-prod` and `destroy-prod` environments | TM-16, TM-29, OR-03 | — | Deferred | [GitHub OIDC table](11-security.md#github-oidc-federated-credentials) | None | [ADR 0002](../adr/0002-prod-approval-gate.md) |
| Three Key Vaults (hub, dev, prod) with 90-day soft delete and purge protection | TM-13, FR-04 | 1b | Planned | [ADR 0003](../adr/0003-persistent-key-vault.md), [Key Vault protection](13-storage-backup-dr.md#key-vault) | None yet | — |
| Secrets catalog and seed script; secrets live in Key Vault only, never in Git, images or Terraform state | TM-33, FR-04 | 1b | Planned | [Secrets catalog](11-security.md#secrets-catalog), [ADR 0003](../adr/0003-persistent-key-vault.md) | None yet | — |
| Persistent Log Analytics workspace: Activity Log, Entra sign-in and Key Vault diagnostic logs, 13-month retention | TM-24, TM-30, TM-43, NFR-07 | 1b | Planned | [Observability](12-observability.md#which-signal-goes-where), [Storage and DR](13-storage-backup-dr.md) | None yet | — |
| One federated credential per workload service account; Key Vault roles scoped to that identity | TM-10, TM-14 | 4 | Planned | [Workload contract](10-workload-contract.md) | None yet | — |
| Secrets mounted by the CSI driver to tmpfs; no Kubernetes Secret unless the chart needs one | TM-11, FR-04 | 4 | Planned | [ADR 0005](../adr/0005-secrets-delivery-csi-not-eso.md), [ADR 0007](../adr/0007-saleor-postgresql-password-auth.md) | None yet | — |
| GitHub App for ArgoCD is read-only; its key sits in the hub Key Vault | TM-24 | 3 | Planned | [ADR 0003](../adr/0003-persistent-key-vault.md), [Deployment workflow](08-deployment-workflow.md) | None yet | — |
| Hub runner identity holds AcrPull only | TM-18 | 3 | Planned | [Where each job runs](08-deployment-workflow.md#where-each-job-runs) | None yet | — |

## Network

| Control | Threats and requirements | Phase | Status | Where | Evidence | Justification |
| --- | --- | --- | --- | --- | --- | --- |
| Hub and spoke VNets with NSGs; no public IPs on NICs | TM-10, TM-14 | 1b | Planned | [Network Security Groups](03-networking.md#network-security-groups) | None yet; the network module is the first module in phase 1b | — |
| Private endpoints with public network access off on every PaaS service | TM-10, TM-12, TM-43 | 4 | Planned | [Private DNS zones](03-networking.md#private-dns-zones), [Data services](10-workload-contract.md#data-services) | None yet | — |
| Private admin path: private AKS API, Azure RBAC for Kubernetes, local accounts off, Bastion or `command invoke`, SSH off on every node pool | TM-27, TM-29 | 3 | Planned | [Security layers in Kubernetes](11-security.md#security-layers-in-kubernetes) | None yet | — |
| NAT Gateway gives a fixed egress IP | TM-40 | 3 | Planned | [NAT Gateway per VNet](03-networking.md#base-edition-nat-gateway-per-vnet) | None yet | — |
| FQDN egress filtering with Azure Firewall application rules | TM-12, TM-40 | 3 | Accepted risk | [Azure Firewall](enterprise-components.md#azure-firewall-hub) | None yet; `seam_firewall` planned with the network module (phase 1b) | [Accepted risks](11-security.md#enterprise-edition-controls-not-built-in-base-edition-accepted-risks) |
| Front Door Premium with WAF, bot rules, rate rules and `X-Azure-FDID` origin lock | TM-01, TM-02, TM-04, TM-06 | 4 | Accepted risk | [Enterprise components](enterprise-components.md) | None yet; `seam_frontdoor` planned with the network module (phase 1b) | [Accepted risks](11-security.md#enterprise-edition-controls-not-built-in-base-edition-accepted-risks), [TM-06](22-threat-model.md#6-threat-register) |
| DDoS Network Protection on the hub VNet | TM-03 | 3 | Accepted risk | [DDoS Network Protection](enterprise-components.md#ddos-network-protection-subscription) | None yet; `seam_ddos` planned with the network module (phase 1b) | [Accepted risks](11-security.md#enterprise-edition-controls-not-built-in-base-edition-accepted-risks) |
| mTLS between services (Cilium mutual authentication or a service mesh) | TM-09 | 3 | Accepted risk | [Security layers in Kubernetes](11-security.md#security-layers-in-kubernetes) | None | [Accepted risks](11-security.md#enterprise-edition-controls-not-built-in-base-edition-accepted-risks) |
| VPN Gateway with IPsec and read-only pull identities | TM-37, TM-38, TM-39 | EE | Enterprise Edition only | [VPN Gateway](enterprise-components.md#vpn-gateway-hub), [On-premises copy](13-storage-backup-dr.md#on-premises-copy) | None yet; `seam_vpn` planned with the network module (phase 1b) | — |

## Kubernetes and GitOps

| Control | Threats and requirements | Phase | Status | Where | Evidence | Justification |
| --- | --- | --- | --- | --- | --- | --- |
| Azure Policy add-on enforces Pod Security Standards baseline from cluster creation | TM-07 | 3 | Planned | [Security layers in Kubernetes](11-security.md#security-layers-in-kubernetes) | None yet | — |
| Default-deny NetworkPolicy in every namespace; Kyverno rejects a namespace without one | TM-08 | 4 | Planned | [Gaps closed, by phase](11-security.md#gaps-closed-by-phase) | None yet | — |
| Kyverno "restricted" profile plus extra rules: non-root, capabilities dropped, seccomp, no privilege escalation, read-only root filesystem, `automountServiceAccountToken: false`, CPU and memory limits | TM-07, TM-41, TM-49 | 4 | Planned | [Gaps closed, by phase](11-security.md#gaps-closed-by-phase) | None yet | — |
| Kyverno namespace-label policies split workload and platform scope | TM-23, TM-34 | 4 | Planned | [Kyverno enforcement scope](08-deployment-workflow.md#kyverno-enforcement-scope-workloads-versus-platform) | None yet | — |
| Kyverno verifies signature, SBOM and provenance in workload namespaces | TM-21, TM-23 | 5 | Planned | [Delivery plan](19-delivery-plan.md), [Kyverno enforcement scope](08-deployment-workflow.md#kyverno-enforcement-scope-workloads-versus-platform) | None yet | — |
| `kyverno test` and `kubeconform` in CI | TM-25 | 3 | Planned | [Deployment workflow](08-deployment-workflow.md) | None yet | — |
| ArgoCD hardening: Entra SSO, local admin off, no ingress, AppProjects that restrict repositories, clusters and namespaces, Cluster Admin scoped to each spoke cluster resource | TM-25, TM-26, TM-34, TM-36 | 3 | Planned | [Gaps closed, by phase](11-security.md#gaps-closed-by-phase), [Deployment workflow](08-deployment-workflow.md) | None yet | — |
| Redis password from Key Vault and TLS between pods and Redis (Azure Managed Redis with Entra ID auth in Enterprise Edition) | TM-50 | 4 | Planned | [Threat model gaps](22-threat-model.md#7-gaps) | None yet | — |
| Saleor dashboard on an internal-only HTTPRoute | TM-48 | 4 | Planned | [Threat model gaps](22-threat-model.md#7-gaps) | None yet | — |
| Django trusted-proxy and host settings behind the gateway | TM-05 | 4 | Planned | [Ingress contract for Django](10-workload-contract.md#ingress-contract-for-django-behind-agc-saleor) | None yet | — |
| PII scrubbing of telemetry at the spoke before export | TM-35 | 3 | Accepted risk | [Security layers in Kubernetes](11-security.md#security-layers-in-kubernetes) | None | [Accepted risks](11-security.md#enterprise-edition-controls-not-built-in-base-edition-accepted-risks) |
| Defender for Containers runtime sensor in live sessions | TM-41 | 6 | Planned | [Gaps closed, by phase](11-security.md#gaps-closed-by-phase) | None yet | — |
| Encryption at host on every AKS node pool | CR-02, CR-03 | 3 | Planned | [ADR 0015](../adr/0015-aks-encryption-at-host.md) | None yet; the subscription feature is registered in [`main.tf`](../../terraform/bootstrap/main.tf) | — |

## Supply chain

| Control | Threats and requirements | Phase | Status | Where | Evidence | Justification |
| --- | --- | --- | --- | --- | --- | --- |
| `images.lock` pins every third-party image by digest | TM-20 | 1a | Implemented | [`images.lock`](../../gitops/images.lock), [ADR 0006](../adr/0006-acr-session-scoped-ghcr-upstream.md) | Renovate dry run detects the file ([delivery plan](19-delivery-plan.md)) | — |
| Images copied to ACR by digest with `oras cp` and `cosign copy` | TM-20, TM-22 | 3 | Planned | [ADR 0006](../adr/0006-acr-session-scoped-ghcr-upstream.md), [Images from ACR only](08-deployment-workflow.md#images-from-acr-only) | None yet | — |
| Every image pulled by digest: cluster images from ACR only (Azure Policy), the hub runner image from ghcr.io | TM-19, TM-20 | 3 | Planned | [Images from ACR only](08-deployment-workflow.md#images-from-acr-only), [Where each job runs](08-deployment-workflow.md#where-each-job-runs) | None yet | — |
| Helm charts pinned by OCI digest and mirrored to ACR | TM-52 | 3 | Planned | [Threat model gaps](22-threat-model.md#7-gaps), [Delivery plan](19-delivery-plan.md) | None yet | — |
| `release-images` workflow: Trivy scan, Syft SBOM, keyless Cosign signature, build provenance | TM-21 | 4 | Planned | [Gaps closed, by phase](11-security.md#gaps-closed-by-phase) | None yet | — |

## Data protection and recovery

| Control | Threats and requirements | Phase | Status | Where | Evidence | Justification |
| --- | --- | --- | --- | --- | --- | --- |
| PostgreSQL point-in-time restore; Blob versioning and soft delete; delete lock on prod resource groups | TM-13, FR-08, NFR-03 | 4 | Planned | [PostgreSQL](13-storage-backup-dr.md#postgresql-flexible-server), [Blob Storage](13-storage-backup-dr.md#blob-storage) | None yet | — |
| Backup storage: Entra-only auth, no anonymous access, diagnostic logs | TM-43 | 4 | Planned | [Storage and DR](13-storage-backup-dr.md) | None yet | — |
| Monthly restore test session | TM-44, NFR-02 | 6 | Planned | [The restore test session](13-storage-backup-dr.md#the-restore-test-session) | None yet: restore tests have not been run | — |
| More security alerts: Key Vault access denied, policy compliance drop, Defender findings | OR-02 | 6 | Planned | [Gaps closed, by phase](11-security.md#gaps-closed-by-phase) | None yet | — |
| Security incident runbook | OR-02, NFR-09 | 6 | Planned | [Gaps closed, by phase](11-security.md#gaps-closed-by-phase) | None yet | — |
| Customer-managed keys (PostgreSQL, Storage including the state account, disks) and the etcd KMS plugin | CR-01, CR-04 | 1a | Accepted risk | [`main.tf`](../../terraform/bootstrap/main.tf) (Checkov skip `CKV2_AZURE_1`) | None yet; `seam_cmk` planned in the AKS module (phase 3) and the PostgreSQL and Blob modules (phase 4) | [Accepted risks](11-security.md#enterprise-edition-controls-not-built-in-base-edition-accepted-risks) |
| Microsoft Sentinel | CR-03, CR-05 | 1b | Accepted risk | [Microsoft Sentinel](enterprise-components.md#microsoft-sentinel-hub) | None | [Accepted risks](11-security.md#enterprise-edition-controls-not-built-in-base-edition-accepted-risks) |

## Threats with no row

| Threat | Reason |
| --- | --- |
| TM-42 | Merged into TM-13 in the [threat model](22-threat-model.md); the controls sit under TM-13 |

## Keeping it current

- At each phase release, the phase's update story (AB#69 to AB#74) sets every control built in that phase to `Implemented` with a Where link and Evidence, and gives every new deferred or accepted decision a Justification link.
- The threat model review at each release ([review record](22-threat-model.md#9-review-record)) updates this register at the same time.
- A new control gets a row here; its threat stays in the threat model.

## Known gaps

- **Conftest has no rules.** `policy/` does not exist, so `conftest verify` passes by skipping until the first phase 2 policy lands ([review F6](../review/2026-12-phase-1a-step-back.md)).
- **CI does not run some existing tests.** The `terraform/bootstrap/` tests and the `block-prod.sh` hook test run by hand only.
- **Most rows are `Planned`.** The threat model rates 32 threats as Mitigated for the target state. Only the CI, tooling and state-account controls exist in the repository today.
- **Several `Implemented` rows have no automated evidence.** They rest on a manual review or on a setting the engineer confirmed. Those rows say "None yet" in Evidence.
- **TM-16 and TM-46 overstate the PR rule.** Both say every change goes through a PR, but no rule requires one (accepted risk above). Correct the wording at the next threat model review.

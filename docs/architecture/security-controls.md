# Security Control Register

*Owner: Mahmood Rajput · Status: planned · ADRs: [0001](../adr/0001-base-and-enterprise-editions.md), [0002](../adr/0002-prod-approval-gate.md), [0003](../adr/0003-persistent-key-vault.md), [0015](../adr/0015-aks-encryption-at-host.md) · Requirements: —*

This register lists every security control from phase 1a to phase 6, one row per control, with a link to where it lives and the evidence that proves it. It is the only place that records **build status**. The [threat model](22-threat-model.md) owns threat status and the threat text; this file links TM IDs and does not copy them. Control design is in [Security](11-security.md).

## How to read it

| Column | Meaning |
| --- | --- |
| Control | What is enforced, in one line |
| Threats and requirements | TM IDs from the threat model, plus CR, NFR, FR, OR and CON IDs from [Requirements](00-requirements.md) |
| Phase | The phase that builds it (`1a` to `6`), or `EE` for an Enterprise Edition component |
| Status | `Built`, `Planned`, `Deferred on purpose`, `Enterprise Edition only` or `Accepted risk` |
| Where | Code, document or ADR that holds the control |
| Evidence | The check that proves it: a CI job, `terraform test` run, Conftest rule, hook test or review record. "None yet" means no automated proof exists |
| Why not | Only for `Deferred on purpose` and `Accepted risk` rows: the ADR or accepted-risk entry |

`Built` means the control exists in the repository or in a setting the engineer confirmed. A control that only exists in a design document is `Planned`, even when the threat model rates its threat as mitigated. The threat model rates the target state; this register shows how far the build has come.

## CI and repository

| Control | Threats and requirements | Phase | Status | Where | Evidence | Why not |
| --- | --- | --- | --- | --- | --- | --- |
| Every third-party Action pinned to a full commit SHA | TM-51 | 1a | Built | [`terraform.yml`](../../.github/workflows/terraform.yml), [`docs.yml`](../../.github/workflows/docs.yml), [`renovate.yml`](../../.github/workflows/renovate.yml), [`release-please.yml`](../../.github/workflows/release-please.yml) | Manual check of all `uses:` lines in the [phase 1a review](../review/2026-12-phase-1a-step-back.md); no automated check | — |
| Renovate raises SHA and image digest updates as PRs | TM-20, TM-51 | 1a | Built | [`renovate.json`](../../renovate.json), [`renovate.yml`](../../.github/workflows/renovate.yml) | Renovate runs; fixes recorded in [CI runbook](../runbook/ci.md) CI-02 and CI-03 | — |
| Dependabot alerts and security updates on; version updates off | TM-51 | 1a | Built | [`dependabot.yml`](../../.github/dependabot.yml), repository settings | Repository settings, set by hand; none yet in code | — |
| Workflow `permissions:` set to the least needed (`contents: read`; release-please writes) | TM-16 | 1a | Built | Four workflows in [`.github/workflows/`](../../.github/workflows/terraform.yml) | None yet | — |
| Required status checks on `main`, enforced for admins | TM-16, TM-46, OR-03 | 1a | Built | [`setup-branch-protection.sh`](../../scripts/setup-branch-protection.sh) | Engineer confirmed the live rule on 2026-12-23 ([review F5](../review/2026-12-phase-1a-step-back.md)); [CI runbook](../runbook/ci.md) CI-01 | — |
| Engineer-only merge after green checks and a self-review; Claude Code never merges | TM-16, TM-25, TM-46, OR-03 | 1a | Built | [PR review policy](11-security.md#pr-review-policy), `gh pr merge` deny rule in [`settings.json`](../../.claude/settings.json) | None yet for the deny rule | — |
| `CODEOWNERS` names the engineer for every path (an ownership record, not an enforced review, because the rule sets no required reviews) | TM-16, TM-25, TM-46 | 1a | Built | [`CODEOWNERS`](../../.github/CODEOWNERS) | None yet | — |
| Second required reviewer on PRs | TM-16, TM-46, CON-04 | 1b | Deferred on purpose | [PR review policy](11-security.md#pr-review-policy) | None | One engineer owns the repository; the requirement starts at two engineers ([ADR 0002](../adr/0002-prod-approval-gate.md), [review F1](../review/2026-12-phase-1a-step-back.md)) |
| Release-please uses its own narrow token, not the default `GITHUB_TOKEN` | TM-16 | 1a | Built | [`release-please.yml`](../../.github/workflows/release-please.yml), [CI runbook](../runbook/ci.md) CI-04 | First release run produced `v0.1.0-a` | — |
| Protection for `v*` release tags | TM-16 | 1b | Planned | [Review F4](../review/2026-12-phase-1a-step-back.md), AB#51 | None yet | — |
| Renovate uses its own token, with a wider scope than release-please (issues and workflows write) | TM-16 | 1a | Built | [`renovate.yml`](../../.github/workflows/renovate.yml), [CI runbook](../runbook/ci.md) CI-04 | Renovate runs; [CI runbook](../runbook/ci.md) CI-02 and CI-03 | — |
| Secret scanning with push protection, private vulnerability reporting and CodeQL | CR-02 | 1a | Built | [Repository settings](11-security.md), [`SECURITY.md`](../../SECURITY.md) | Repository settings, set by hand on 2026-12-09; none yet in code | — |
| GitHub repository settings managed as code | CR-02 | 1b | Planned | [Repository settings](11-security.md) | None yet | — |
| Checkov scan of `terraform/` | CR-02 | 1a | Built | [`terraform.yml`](../../.github/workflows/terraform.yml) | Terraform workflow check | — |
| tflint on every changed module | CR-02 | 1a | Built | [`terraform.yml`](../../.github/workflows/terraform.yml) | Terraform workflow check | — |
| `terraform test` (plan only, mock provider) on every module | CR-02 | 1a | Built | [`terraform.yml`](../../.github/workflows/terraform.yml), [bootstrap tests](../../terraform/bootstrap/tests/bootstrap.tftest.hcl) | Terraform workflow check | — |
| Docs checks: links, tone, requirement trace | CR-02, CR-03, CR-05 | 1a | Built | [`docs.yml`](../../.github/workflows/docs.yml), [`check_docs.py`](../../scripts/docs/check_docs.py) | Docs workflow check | — |
| Conftest plan policies, one rule per Azure Policy with the same `edition` condition | CR-02, CR-03 | 2 | Planned | [`terraform.yml`](../../.github/workflows/terraform.yml), [Testing](07-testing.md) | None yet: `policy/` does not exist, so `conftest verify` passes by skipping ([review F6](../review/2026-12-phase-1a-step-back.md)) | — |

## Engineering tooling

| Control | Threats and requirements | Phase | Status | Where | Evidence | Why not |
| --- | --- | --- | --- | --- | --- | --- |
| Claude Code deny list: no `terraform`, `terragrunt`, `kubectl` or `az` mutations, no `gh pr merge`, `gh api` or `gh secret` | TM-45, TM-46 | 1a | Built | [`settings.json`](../../.claude/settings.json) | None yet for the deny rules themselves | — |
| `block-prod.sh` hook blocks production commands from Claude Code | TM-29, TM-45 | 1a | Built | [`block-prod.sh`](../../.claude/hooks/block-prod.sh) | [`test_block_prod.sh`](../../tests/hooks/test_block_prod.sh), 40 cases | — |
| `pre-pr.sh` hook runs the full check suite on `gh pr create` | TM-46 | 1a | Built | [`pre-pr.sh`](../../.claude/hooks/pre-pr.sh) | None yet | — |
| Review agents for Terraform, Kubernetes and security changes | TM-46 | 1a | Built | [`.claude/agents/`](../../.claude/agents/security-reviewer.md) | None yet | — |
| `sp-claude-reader`: Reader and Cost Management Reader on resource groups only, no data-plane roles | TM-45 | 1b | Planned | [GitHub OIDC table](11-security.md), [Claude Code setup](18-claude-code-setup.md) | None yet | — |
| No approval gate on Azure DevOps MCP work-item writes | TM-47 | 1a | Accepted risk | [Accepted risks](11-security.md) | None | Work items sit outside the security boundary; likelihood 1, impact 1 ([threat model](22-threat-model.md)) |
| Remediation agent proposals checked by a policy outside the model | — | EE | Enterprise Edition only | [Automated Remediation](16-automated-remediation.md) | None | — |

## Terraform state account

| Control | Threats and requirements | Phase | Status | Where | Evidence | Why not |
| --- | --- | --- | --- | --- | --- | --- |
| Shared key access off (Entra-only auth), TLS 1.2, no public blobs, private containers | TM-31 | 1a | Built | [`main.tf`](../../terraform/bootstrap/main.tf) | [`bootstrap.tftest.hcl`](../../terraform/bootstrap/tests/bootstrap.tftest.hcl): `shared_key_access_is_disabled`, `tls_version_is_1_2`, `containers_are_private` | — |
| Data access for named identities only (engineer holds Blob Data Contributor per container) | TM-31, TM-43 | 1a | Built | [`main.tf`](../../terraform/bootstrap/main.tf) | `bootstrap.tftest.hcl`: `engineer_has_contributor_on_*` | — |
| Blob versioning and 30-day blob soft delete | TM-32, NFR-02 | 1a | Built | [`main.tf`](../../terraform/bootstrap/main.tf) | `bootstrap.tftest.hcl`: `blob_versioning_is_enabled`, `soft_delete_is_30_days` | — |
| `CanNotDelete` lock on the account | TM-31, TM-32 | 1a | Built | [`main.tf`](../../terraform/bootstrap/main.tf) | `bootstrap.tftest.hcl`: `delete_lock_is_cannot_delete` | — |
| State locking by the `azurerm` backend | TM-32 | 1a | Built | [`backend.tf`](../../terraform/bootstrap/backend.tf) | None yet | — |
| Container soft delete on state containers | TM-32 | 1b | Planned | [Review F2](../review/2026-12-phase-1a-step-back.md), AB#57 | None yet | — |
| Public endpoint on the state account, reached by GitHub-hosted runners and the engineer | TM-31, TM-33 | 1a | Accepted risk | [`main.tf`](../../terraform/bootstrap/main.tf) (Checkov skips `CKV2_AZURE_33`, `CKV_AZURE_59`), [Bootstrap](bootstrap.md) | Checkov skip comments cite the reason | [Accepted risks](11-security.md), [Bootstrap](bootstrap.md) step B8 |
| Policy exemption for the state account, scoped and expiring | TM-31 | 2 | Planned | [Bootstrap](bootstrap.md), [Governance](04-governance-enterprise-layer.md) | None yet; the ADR for the exemption is not drafted | — |
| State holds resource IDs but no plaintext secrets | TM-33 | 1a | Accepted risk | [ADR 0003](../adr/0003-persistent-key-vault.md), [ADR 0007](../adr/0007-saleor-postgresql-password-auth.md) | None | Resource IDs are not secret; Entra auth and named identities are the control ([threat model](22-threat-model.md)) |
| Locally redundant storage and platform-managed keys on the state account | CR-04 | 1a | Enterprise Edition only | [`main.tf`](../../terraform/bootstrap/main.tf) (Checkov skips `CKV_AZURE_206`, `CKV2_AZURE_1`), [Enterprise components](enterprise-components.md) | Checkov skip comments | — |
| `EncryptionAtHost` subscription feature registered | — | 1a | Built | [`main.tf`](../../terraform/bootstrap/main.tf), [ADR 0015](../adr/0015-aks-encryption-at-host.md) | None yet | — |

## Azure Policy and governance

| Control | Threats and requirements | Phase | Status | Where | Evidence | Why not |
| --- | --- | --- | --- | --- | --- | --- |
| Management groups, policy assignments and exemptions in Terraform | CR-02, CR-03, CR-05 | 2 | Planned | [Governance](04-governance-enterprise-layer.md), [Delivery plan](19-delivery-plan.md) | None yet | — |
| Deny public network access on Storage | TM-31, TM-43 | 2 | Planned | [Bootstrap](bootstrap.md), [Governance](04-governance-enterprise-layer.md) | None yet | — |
| Key Vault purge-protection rule | TM-13, FR-04 | 2 | Planned | [ADR 0003](../adr/0003-persistent-key-vault.md), [Delivery plan](19-delivery-plan.md) | None yet | — |
| Budget guard: Deny on named expensive SKUs and an alert at EUR 450 | CON-03 | 2 | Planned | [ADR 0001](../adr/0001-base-and-enterprise-editions.md), [Delivery plan](19-delivery-plan.md) | None yet | — |
| Budget-control ADR before the free trial ends | CON-03 | 1b | Planned | [Phase 1a review, open items](../review/2026-12-phase-1a-step-back.md), AB#59 | None yet | — |
| Defender for Cloud foundational CSPM (free) | CR-02, CR-05 | 2 | Planned | [Security](11-security.md) | None yet | — |
| Entra MFA and Conditional Access | TM-27 | 2 | Planned | [Security](11-security.md) | None yet | — |
| PIM-eligible roles with an approver identity | TM-27, TM-29 | 2 | Planned | [Security](11-security.md) | None yet | — |
| Alert when a role assignment is created outside a CI identity | TM-17, TM-29 | 2 | Planned | [Security](11-security.md) | None yet | — |
| Alert on every break-glass sign-in | TM-27, TM-28 | 2 | Planned | [Security](11-security.md) | None yet | — |
| Break-glass accounts excluded from Conditional Access | TM-28 | 2 | Accepted risk | [Accepted risks](11-security.md) | Alert row above | They are the last-resort admin path when PIM or Conditional Access is down; a sole engineer cannot approve their own PIM activation ([Accepted risks](11-security.md)) |

## Identity and secrets

| Control | Threats and requirements | Phase | Status | Where | Evidence | Why not |
| --- | --- | --- | --- | --- | --- | --- |
| GitHub OIDC identities per environment, exact-subject federated credentials, Contributor on resource groups only, no role-assignment rights | TM-15, TM-16, TM-17 | 1b | Planned | [GitHub OIDC table](11-security.md), [Subscription model](02-subscription-model.md) | None yet | — |
| Deployment-branch rule: the `apply-*` and `destroy-*` GitHub environments accept `main` only, so a workflow pushed on another branch cannot get an OIDC token | TM-15, TM-16 | 1b | Planned | [GitHub OIDC table](11-security.md#github-oidc-federated-credentials) | None yet | — |
| Prod apply with no required reviewer on the GitHub environment | TM-16, TM-29, OR-03 | 5 | Deferred on purpose | [GitHub OIDC table](11-security.md) | None | One engineer; required reviewers return with the first team member ([ADR 0002](../adr/0002-prod-approval-gate.md)) |
| Three Key Vaults (hub, dev, prod) with 90-day soft delete and purge protection | TM-13, FR-04 | 1b | Planned | [ADR 0003](../adr/0003-persistent-key-vault.md), [Security](11-security.md) | None yet | — |
| Secrets catalog and seed script; secrets live in Key Vault only | FR-04 | 1b | Planned | [Secrets catalog](11-security.md) | None yet | — |
| Persistent Log Analytics workspace with Activity Log and Entra sign-in logs, 13-month retention | TM-30, NFR-07 | 1b | Planned | [Observability](12-observability.md), [Storage and DR](13-storage-backup-dr.md) | None yet | — |
| Key Vault diagnostic logs (every secret read) to the persistent workspace | TM-24, TM-43 | 1b | Planned | [Observability](12-observability.md) | None yet | — |
| One federated credential per workload service account; Key Vault roles scoped to that identity | TM-10, TM-14 | 4 | Planned | [Workload contract](10-workload-contract.md) | None yet | — |
| Secrets mounted by the CSI driver to tmpfs; no Kubernetes Secret unless the chart needs one | TM-11, FR-04 | 4 | Planned | [ADR 0005](../adr/0005-secrets-delivery-csi-not-eso.md), [ADR 0007](../adr/0007-saleor-postgresql-password-auth.md) | None yet | — |
| GitHub App for ArgoCD is read-only; its key sits in the hub Key Vault | TM-24 | 3 | Planned | [ADR 0003](../adr/0003-persistent-key-vault.md), [Deployment workflow](08-deployment-workflow.md) | None yet | — |
| Hub runner identity holds AcrPull only | TM-18 | 3 | Planned | [Deployment workflow](08-deployment-workflow.md) | None yet | — |
| Customer-managed keys and the etcd KMS plugin | CR-01, CR-04 | EE | Enterprise Edition only | [Accepted risks](11-security.md), [Enterprise components](enterprise-components.md) | Seam tests in module `tests/` | — |

## Network

| Control | Threats and requirements | Phase | Status | Where | Evidence | Why not |
| --- | --- | --- | --- | --- | --- | --- |
| Hub and spoke VNets with NSGs; no public IPs on NICs | TM-10, TM-14 | 1b | Planned | [Networking](03-networking.md) | None yet; the network module is the first module in phase 1b | — |
| Private endpoints with public network access off on every PaaS service | TM-10, TM-12, TM-43 | 4 | Planned | [Networking](03-networking.md), [Workload contract](10-workload-contract.md) | None yet | — |
| Private AKS API server; Azure RBAC for Kubernetes; local accounts off | TM-27, TM-29 | 3 | Planned | [Security](11-security.md) | None yet | — |
| Bastion and `command invoke` instead of public SSH; SSH off on every node pool | TM-27, TM-29 | 3 | Planned | [Security](11-security.md) | None yet | — |
| NAT Gateway gives a fixed egress IP | TM-40 | 3 | Planned | [Networking](03-networking.md) | None yet | — |
| No egress filtering by FQDN | TM-12, TM-40 | 3 | Accepted risk | [Accepted risks](11-security.md) | None | NAT Gateway allows all outbound traffic in Base Edition; Azure Firewall is an Enterprise Edition component ([Accepted risks](11-security.md)) |
| Azure Firewall with FQDN rules | TM-12, TM-40 | EE | Enterprise Edition only | [Enterprise components](enterprise-components.md) | Seam tests in the network module | — |
| No WAF, bot filtering or origin lock in front of the gateway | TM-01, TM-02, TM-04 | 4 | Accepted risk | [Accepted risks](11-security.md) | None | The gateway is public without Front Door in Base Edition ([Accepted risks](11-security.md)) |
| Front Door Premium with WAF, bot rules and `X-Azure-FDID` origin lock | TM-01, TM-02, TM-04 | EE | Enterprise Edition only | [Enterprise components](enterprise-components.md) | Seam test `seam_frontdoor` | — |
| No per-IP rate limit at the gateway beyond platform defaults | TM-06 | 4 | Accepted risk | [Threat model](22-threat-model.md) | None | Front Door WAF rate rules are the Enterprise Edition control ([TM-06](22-threat-model.md)) |
| No DDoS Network Protection | TM-03 | 3 | Accepted risk | [Accepted risks](11-security.md) | None | Cost; the plan is an Enterprise Edition component ([Accepted risks](11-security.md)) |
| No mTLS between services | TM-09 | 3 | Accepted risk | [Accepted risks](11-security.md) | None | Default-deny network policy and private networking cover Base Edition ([Accepted risks](11-security.md)) |
| VPN Gateway with IPsec and read-only pull identities | TM-37, TM-38, TM-39 | EE | Enterprise Edition only | [Enterprise components](enterprise-components.md), [Storage and DR](13-storage-backup-dr.md) | Seam test `seam_vpn` | — |

## Kubernetes and GitOps

| Control | Threats and requirements | Phase | Status | Where | Evidence | Why not |
| --- | --- | --- | --- | --- | --- | --- |
| Azure Policy add-on enforces Pod Security Standards baseline from cluster creation | TM-07 | 3 | Planned | [Security](11-security.md) | None yet | — |
| Default-deny NetworkPolicy in every namespace; Kyverno rejects a namespace without one | TM-08 | 4 | Planned | [Security](11-security.md) | None yet | — |
| Kyverno "restricted" profile: non-root, capabilities dropped, seccomp, no privilege escalation, read-only root filesystem | TM-07 | 4 | Planned | [Security](11-security.md) | None yet | — |
| `automountServiceAccountToken: false` on workload pods | TM-49 | 4 | Planned | [Security](11-security.md) | None yet | — |
| CPU and memory requests and limits on every container | TM-41 | 4 | Planned | [Security](11-security.md) | None yet | — |
| Kyverno namespace-label policies split workload and platform scope | TM-23, TM-34 | 4 | Planned | [Deployment workflow](08-deployment-workflow.md) | None yet | — |
| Kyverno verifies signature, SBOM and provenance in workload namespaces | TM-21, TM-23 | 5 | Planned | [Delivery plan](19-delivery-plan.md), [Deployment workflow](08-deployment-workflow.md) | None yet | — |
| `kyverno test` and `kubeconform` in CI | TM-25 | 3 | Planned | [Deployment workflow](08-deployment-workflow.md) | None yet | — |
| ArgoCD: Entra SSO, local admin off, no ingress | TM-34 | 3 | Planned | [Security](11-security.md) | None yet | — |
| AppProjects restrict repositories, clusters and namespaces | TM-25, TM-26, TM-34 | 3 | Planned | [Deployment workflow](08-deployment-workflow.md) | None yet | — |
| ArgoCD Cluster Admin scoped to each spoke cluster resource only | TM-26, TM-36 | 3 | Planned | [Deployment workflow](08-deployment-workflow.md) | None yet | — |
| Redis password from Key Vault and TLS between pods and Redis | TM-50 | 4 | Planned | [Threat model gaps](22-threat-model.md) | None yet | — |
| Saleor dashboard on an internal-only HTTPRoute | TM-48 | 4 | Planned | [Threat model gaps](22-threat-model.md) | None yet | — |
| Django trusted-proxy and host settings behind the gateway | TM-05 | 4 | Planned | [Workload contract](10-workload-contract.md) | None yet | — |
| Telemetry between clusters may carry personal data | TM-35 | 3 | Accepted risk | [Accepted risks](11-security.md) | None | Filtering is costly and Base Edition holds no production customer data, CON-06 ([Accepted risks](11-security.md)) |
| Defender for Containers runtime sensor in live sessions | TM-41 | 6 | Planned | [Security](11-security.md) | None yet | — |
| Encryption at host on every AKS node pool | — | 3 | Planned | [ADR 0015](../adr/0015-aks-encryption-at-host.md) | None yet | — |
| Azure Managed Redis with Entra ID auth replaces in-cluster Redis | TM-50 | EE | Enterprise Edition only | [Enterprise components](enterprise-components.md) | None | — |

## Supply chain

| Control | Threats and requirements | Phase | Status | Where | Evidence | Why not |
| --- | --- | --- | --- | --- | --- | --- |
| `images.lock` pins every third-party image by digest | TM-20 | 1a | Built | [`images.lock`](../../gitops/images.lock), [ADR 0006](../adr/0006-acr-session-scoped-ghcr-upstream.md) | Renovate dry run detects the file ([delivery plan](19-delivery-plan.md)) | — |
| Images copied to ACR by digest with `oras cp` and `cosign copy` | TM-20, TM-22 | 3 | Planned | [ADR 0006](../adr/0006-acr-session-scoped-ghcr-upstream.md), [Deployment workflow](08-deployment-workflow.md) | None yet | — |
| All images come from ACR by digest (Azure Policy) | TM-19, TM-20 | 3 | Planned | [Security](11-security.md) | None yet | — |
| Hub runner image pulled by digest | TM-19 | 3 | Planned | [Deployment workflow](08-deployment-workflow.md) | None yet | — |
| Helm charts pinned by OCI digest and mirrored to ACR | TM-52 | 3 | Planned | [Threat model gaps](22-threat-model.md), [Delivery plan](19-delivery-plan.md) | None yet | — |
| `release-images` workflow: Trivy scan, Syft SBOM, keyless Cosign signature, build provenance | TM-21 | 4 | Planned | [Security](11-security.md) | None yet | — |

## Data protection and recovery

| Control | Threats and requirements | Phase | Status | Where | Evidence | Why not |
| --- | --- | --- | --- | --- | --- | --- |
| PostgreSQL point-in-time restore; Blob versioning and soft delete; delete lock on prod resource groups | TM-13, FR-08, NFR-03 | 4 | Planned | [Storage and DR](13-storage-backup-dr.md) | None yet | — |
| Backup storage: Entra-only auth, no anonymous access, diagnostic logs | TM-43 | 4 | Planned | [Storage and DR](13-storage-backup-dr.md) | None yet | — |
| Monthly restore test session | TM-44, NFR-02 | 6 | Planned | [Storage and DR](13-storage-backup-dr.md) | None yet: restore tests have not been run | — |
| More security alerts: Key Vault access denied, policy compliance drop, Defender findings | OR-02 | 6 | Planned | [Security](11-security.md) | None yet | — |
| Security incident runbook | OR-02, NFR-09 | 6 | Planned | [Security](11-security.md) | None yet | — |
| Microsoft Sentinel | CR-03, CR-05 | EE | Enterprise Edition only | [Accepted risks](11-security.md), [Enterprise components](enterprise-components.md) | None | — |

## Threats with no row

| Threat | Reason |
| --- | --- |
| TM-42 | Merged into TM-13 in the [threat model](22-threat-model.md); the controls sit under TM-13 |

## Known gaps

- **Conftest has no rules.** `policy/` does not exist, so `conftest verify` passes by skipping until the first phase 2 policy lands ([review F6](../review/2026-12-phase-1a-step-back.md)).
- **Most rows are `Planned`.** The threat model rates 42 threats as mitigated for the target state. Only the CI, tooling and state-account controls exist in the repository today.
- **Several `Built` rows have no automated evidence.** They rest on a manual review or on a setting the engineer confirmed. Those rows say "None yet" in Evidence.

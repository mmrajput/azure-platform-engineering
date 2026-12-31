# Delivery Plan

*Owner: Mahmood Rajput · Status: planned · ADRs: [0010](../adr/0010-delivery-scope.md) · Requirements: FR-10*

Ship the project in small, finished phases, and document each one before moving to the next.

## Deliver in phases

Each phase is deployed end to end, documented and tagged as a release before the next starts. A phase is a vertical cut that works, not a horizontal layer finished in isolation.

| Phase | Done when | Release |
| --- | --- | --- |
| 1a. Repo and state | Repo, `CLAUDE.md` and `.claude/` from doc 18, minimal CI (`hcl fmt`, `fmt`, `validate`, `tflint`, `checkov`, `terraform test`, `conftest verify`, `check_docs trace`), Terraform state backend bootstrapped with its policy exemption (see [`bootstrap.md`](bootstrap.md)); Renovate configured — dry run shows images.lock and chart versions detected | v0.1.0-a |
| 1b. Foundation | Persistent layer (`_global/foundation` and `_global/monitoring`: resource groups, OIDC identities with their federated credentials, budgets, Log Analytics), GitHub hardening, Azure DevOps project created; first module (`terraform/modules/network`) frozen as the canonical pattern — its `tests/` must pass all seam tests including `reserved_subnets_exist` (guards `AzureFirewallSubnet`, `AzureFirewallManagementSubnet`, `GatewaySubnet`, resolver subnets), `seam_firewall.tftest.hcl`, `seam_vpn.tftest.hcl`, `seam_resolver.tftest.hcl`, `seam_ddos.tftest.hcl`, `seam_frontdoor.tftest.hcl`, `seam_flow_log.tftest.hcl`, and `seam_hub_provider.tftest.hcl` (mocks the default provider and the `hub` alias); Conftest `policy/testdata/` includes fixtures for both Base Edition and Enterprise Edition-valued plans (SA-37, SA-42); the pre-trial Entra P2 fallback test runs against a disposable resource group in `rg-ci-test` and the result is recorded | v0.1.0-b |
| 2. Governance | Management groups and Azure Policy in Terraform (including the **budget guard**: Deny on named expensive SKUs + €500 budget alert, guard 4 of [ADR 0001](../adr/0001-base-and-enterprise-editions.md), and the purge-protection rule per [ADR 0003](../adr/0003-persistent-key-vault.md)), Entra groups, PIM-eligible roles with an approver, break-glass accounts, first security alerts, `scripts/smoke/wait-for-policy.sh` written and run once | v0.2 |
| 3. Hub and first cluster | Four hub stacks, hub runner, images mirrored into ACR, dev spoke, private AKS with Cilium, ArgoCD and the monitoring stack running; AKS module `tests/` includes `seam_cmk.tftest.hcl` (guards `disk_encryption_set_id` seam) and ACR module `tests/` includes `seam_georeplications.tftest.hcl` (guards `georeplications = []` seam); upstream Helm charts pinned by OCI digest and mirrored to ACR (threat model TM-52) | v0.3 |
| 4. Workload live in dev | PostgreSQL and Blob behind private endpoints — both modules include `seam_cmk.tftest.hcl` (guards `cmk_key_id = null` seam); Application Gateway for Containers, `dev/argocd-registration` gains its `dependency` on `dev/ingress` and passes `alb_id`, then the `addon-alb-controller` label is turned on (`alb_id` is optional until then, see [`08-deployment-workflow.md`](08-deployment-workflow.md)), in-cluster Redis, platform add-ons, the reference workload signed and reachable over HTTPS (Django-behind-AGC settings per [`10-workload-contract.md`](10-workload-contract.md), migrations and seed dataset per [ADR 0008](../adr/0008-saleor-migrations-and-seed-data.md), PostgreSQL password path per [ADR 0007](../adr/0007-saleor-postgresql-password-auth.md)), `platform-service-template` repository and `platform-chart` Helm library chart (the consumer surface in [`21-developer-experience.md`](21-developer-experience.md)), monitoring dashboards; the public DNS zone and domain for the workload's public hostnames (FR-06; the domain, where the zone is hosted and the certificate challenge are decided in an ADR at the start of the phase, and the zone is added to `_global/foundation` then); **Next.js storefront (pending [ADR 0012](../adr/0012-nextjs-storefront.md)):** storefront Deployment, HPA, HTTPRoute, CORS config in Saleor Helm values, smoke test covering catalog → cart → checkout (FR-10); Redis authentication via Key Vault password (TM-50); Saleor dashboard network exposure decision implemented (TM-48) | v0.4 |
| 5. Promotion *(design + recorded walkthrough, per [ADR 0010](../adr/0010-delivery-scope.md))* | Prod spoke with PostgreSQL on General Purpose with zone-redundant HA ([ADR 0021](../adr/0021-prod-postgresql-general-purpose.md); request 8 vCPUs for `standardDDSv5Family` first, see [Cost Estimate](14-cost-estimate.md)), image signing enforced by Kyverno, promotion dev → prod via GitOps — all authored in code and validated by CI; **not applied continuously.** Shown through one recorded walkthrough that stands up prod, runs one dev→prod digest promotion, executes `scripts/smoke/prod.sh` and tears down. Session cost ~€16–19 (see [Cost Estimate](14-cost-estimate.md) Scenarios). | v0.5 (design-only) |
| 6. SRE and operations *(design + restore test session, per [ADR 0010](../adr/0010-delivery-scope.md))* | SLOs, error budgets, burn-rate alerts, runbooks, Azure Backup for AKS, DR runbook, FinOps dashboards — authored in code and validated by CI. Operational proof comes from the **monthly restore test session** (see [Storage, Backup and DR](13-storage-backup-dr.md) — The restore test session), not from a continuous prod. One game-day is run during a restore test session and its postmortem committed. | v0.6 (design + monthly drill) |
| — | Only Base Edition modules and stacks are built. Enterprise Edition components are documented in [Enterprise Components](enterprise-components.md) and built per customer requirement, each through its own ADR. | — |

- The first module Claude writes (terraform/modules/network) is reviewed closely, together with its tests, and then frozen as the canonical pattern. Every later ticket is told to read it first. Agents work by pattern-matching against existing code, so the first module sets the quality of everything after it; time spent reviewing it returns more than time spent reviewing any later one.
- Each phase is one Azure DevOps epic; nothing from the next phase starts until the current one is released.
- Every phase is coded **and** deployed before the next begins. There is no code-only phase: unvalidated Terraform accumulates errors that only surface at apply, and debugging them all at once is far harder than one phase at a time.
- Every architecture decision is an ADR decided and signed by the engineer; Claude drafts the options.
- Every release gets a changelog (release-please) and a walkthrough in `docs/walkthrough/`.
- **Scope decision (ADR 0010, Accepted):** this project stops the live build after phase 4. Phases 5 and 6 above are design + recorded walkthrough + monthly restore test session, not continuous operation. The €500 budget is spent on running Base Edition dev, not on running prod 24/7.

## Project deliverables

Each phase produces the following artefacts alongside the code.

| Item | Content |
| --- | --- |
| README top | One-line pitch, the Azure diagram, a status table (Base Edition: built / Enterprise Edition component: documented), badges for CI status and latest release |
| Platform walkthrough | 3 minutes: architecture, a pull request flowing to prod, a dashboard, an incident drill |
| Decision records | 6–10 short ADRs, each signed by the engineer: hub-and-spoke, single subscription, persistent layer, Terragrunt for stack wiring, Terraform over Bicep for governance, region, access to private clusters, Cilium and Gateway API, GitOps, Base Edition and Enterprise Edition scope |
| Walkthroughs | One per phase, written at release: what was built, why, and what was rejected |
| Postmortem | One realistic incident from a game-day, written blameless with action items |
| Cost page | Cost per session, what the whole build cost, what each Enterprise Edition component would add for a customer, and how cost is controlled |

All content is original; no client systems, names, IPs or documents are used.

# Portfolio Delivery Plan

Ship the project in small, finished phases, and present each one so a hiring manager understands it in two minutes.

## Deliver in phases

Each phase is deployed end to end, documented and tagged as a release before the next starts. A phase is a vertical cut that works, not a horizontal layer finished in isolation.

| Phase | Done when | Release |
| --- | --- | --- |
| 1. Foundation | Repo, CI with tests from day one, Terraform state backend, persistent layer (resource groups, OIDC identities, budgets, Log Analytics), GitHub hardening, Azure DevOps project created | v0.1 |
| 2. Governance | Management groups and Azure Policy in Terraform, Entra groups, PIM-eligible roles with an approver, break-glass accounts, first security alerts | v0.2 |
| 3. Hub and first cluster | Four hub stacks, hub runner, images mirrored into ACR, dev spoke, private AKS with Cilium, ArgoCD and the monitoring stack running | v0.3 |
| 4. Workload live in dev | PostgreSQL and Blob behind private endpoints, Application Gateway for Containers, in-cluster Redis, platform add-ons, the reference workload signed and reachable over HTTPS, monitoring dashboards | v0.4 |
| 5. Promotion | Prod spoke, image signing enforced by Kyverno, promotion dev → prod via GitOps | v0.5 |
| 6. SRE and operations | SLOs, error budgets, burn-rate alerts, runbooks, a load test, one game-day with a postmortem, Azure Backup for AKS, DR runbook, FinOps dashboards | v0.6 |
| — | Enterprise components stay documented; any of them moves into a later release only through an ADR | — |

- The first module Claude writes (terraform/modules/network) is reviewed closely, together with its tests, and then frozen as the canonical pattern. Every later ticket is told to read it first. Agents work by pattern-matching against existing code, so the first module sets the quality of everything after it; time spent reviewing it returns more than time spent reviewing any later one.
- Each phase is one Azure DevOps epic; nothing from the next phase starts until the current one is released.
- Every phase is coded **and** deployed before the next begins. There is no code-only phase: unvalidated Terraform accumulates errors that only surface at apply, and debugging them all at once is far harder than one phase at a time.
- Every architecture decision is an ADR decided and signed by the engineer; Claude drafts the options.
- Every release gets a changelog (release-please), a walkthrough in docs/walkthrough/, and a LinkedIn post with one screenshot or diagram.
- If time runs short, stop after phase 4: a working, documented platform beats an unfinished full design. Phase 4 is the first phase with a running application.

## Make it skimmable

The repository front page answers three questions within two minutes: what is it, does it work, how do you think.

| Item | Content |
| --- | --- |
| README top | One-line pitch, the Azure diagram, a status table (Demo: built / Enterprise: documented), badges for CI status and latest release |
| Demo video | 3 minutes: architecture, a pull request flowing to prod, a dashboard, an incident drill |
| Decision records | 6–10 short ADRs, each signed by the engineer: hub-and-spoke, single subscription, persistent layer, Terragrunt for stack wiring, Terraform over Bicep for governance, region, access to private clusters, Cilium and Gateway API, GitOps, Demo vs Enterprise scope |
| Walkthroughs | One per phase, written at release: what was built, why, and what was rejected |
| Postmortem | One realistic incident from a game-day, written blameless with action items |
| Workflow proof | Screenshots of the Azure DevOps board and linked pull requests (AI-assisted, human-decided) |
| Cost page | Cost per session, what the whole build cost, what the Enterprise design would cost a customer, and how cost is controlled |
| Portfolio site | One project page on mmrajput.github.io linking repo, video and docs |

All content is original; no client systems, names, IPs or documents are used.

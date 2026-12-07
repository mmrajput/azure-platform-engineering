# Azure Reference Architecture

A production-style Azure platform on AKS, built by one engineer with Terraform, Terragrunt, ArgoCD and GitHub Actions, with the work tracked in Azure DevOps Boards. Saleor, an open-source e-commerce app, is the reference workload; the platform runs any containerised application.

**Status: design complete, build starting.** The architecture and ADRs are in place; no Azure resources have been deployed yet. Phases are defined in [19 — Portfolio Delivery Plan](19-portfolio-delivery-plan.md).

To understand the project in two minutes, read the [Overview](01-overview.md) for the architecture, the [Delivery Plan](19-portfolio-delivery-plan.md) for what each release contains, and the [Cost Estimate](14-cost-estimate.md) for how Base Edition runs on a personal budget and what each Enterprise Edition component adds to cost.

## Status

| Part | Status |
| --- | --- |
| Hub and spoke network, private AKS with Cilium, ArgoCD GitOps, PostgreSQL, Blob, Key Vault, ACR, ingress through Application Gateway for Containers, signed images | Base Edition: planned (phases 3–4) |
| Management groups, Azure Policy, PIM, OIDC from GitHub, budgets, security alerts | Base Edition: planned (phases 1–2), in the persistent layer |
| Observability: Azure Monitor for Azure resources; Prometheus, Loki, Tempo and Grafana for Kubernetes; SLOs, load test, tested restores | Base Edition: planned (phases 3–6) |
| Azure Firewall, VPN Gateway, DNS Private Resolver, Front Door Premium with WAF, three availability zones, zone-redundant PostgreSQL, Azure Managed Redis, a QA environment, one subscription per environment | Enterprise Edition component: documented, built per customer requirement |
| Regional DR, on-premises backup copy, Azure Managed Grafana, Sentinel, remediation agent, Arc, GPU pool, data platform | Enterprise Edition component: documented, built per customer requirement |

The platform is created from code at the start of each working session and destroyed at the end. Base Edition costs about €1.27 per hour (€1.62 with Bastion and Defender on), roughly €13 per 10-hour session. Left running 24/7 it would cost about €930–1,180 a month; built and shown on demand, the whole project is estimated at €240–475 against a €500 limit (prices from the Azure Pricing Calculator, 26 November 2026; details in the [Cost Estimate](14-cost-estimate.md)). Only a small persistent layer stays: the Terraform state, resource groups, identities, policy, budgets and one capped Log Analytics workspace.

## Interactive portfolio page

The interactive walkthrough lives at [mmrajput.github.io/project-portfolio/projects/azure-platform-engineering](https://mmrajput.github.io/project-portfolio/projects/azure-platform-engineering/) (source in the [`mmrajput/project-portfolio`](https://github.com/mmrajput/project-portfolio/tree/main/projects/azure-platform-engineering) repository). The page has seven tabs: **Architecture** (full landing-zone map with Demo and Enterprise views, phase filter, and a detail panel per component), **Infrastructure & GitOps**, **Delivery Workflow**, **Developer Experience**, **Security**, **Observability** and **Resilience**. The architecture map is interactive — click a component for rationale, rejected alternatives and the monthly cost with its price source.

**Cross-repo link check.** The portfolio page is a single point of failure for anyone finding the project through the portfolio site — a renamed repository or a deleted project folder on the portfolio side silently breaks every inbound link. A CI check in this repository (`.github/workflows/portfolio-link-check.yaml`, scheduled daily plus on `main` push) runs `curl --head --fail https://mmrajput.github.io/project-portfolio/projects/azure-platform-engineering/` and fails the workflow on anything other than HTTP 200, so a drift is caught in this repo's Actions tab rather than through a cold recruiter click.

## Files

**Foundation — read these before anything else**

| File | What it covers | Read when |
| --- | --- | --- |
| [01-overview.md](01-overview.md) | Architecture diagram, building blocks mapped to Azure services, Cilium on AKS note | Starting any phase; deciding which Azure service fills a role |
| [02-subscription-model.md](02-subscription-model.md) | Enterprise subscription-per-environment pattern, single-subscription compensating controls | Identities, RBAC scopes, resource group naming, policy scope, budgets |
| [03-networking.md](03-networking.md) | Hub-and-spoke topology, address space allocation, subnet design, peering, outbound egress, DNS resolution, NSGs, private endpoints | Anything touching VNets, subnets, private endpoints, DNS, Bastion, Firewall, or App Gateway for Containers |
| [04-governance-enterprise-layer.md](04-governance-enterprise-layer.md) | Management groups, Azure Policy assignments, PIM, GitHub Actions with OIDC, AKS day-two operations | Governance, access, networking and egress, AKS day-two settings |
| [bootstrap.md](bootstrap.md) | First-time manual order on a fresh tenant: tenant sign-up, break-glass, state account, `_global/*`, policy propagation wait | **On a fresh tenant only.** Never during a normal session |
| [enterprise-components.md](enterprise-components.md) | Per-component playbook for every Enterprise Edition component, including its state and subscription bootstrap | **Only when adding an Enterprise Edition component for a real customer.** Status: designed, not yet executed |

**IaC and deployment machinery**

| File | What it covers | Read when |
| --- | --- | --- |
| [05-iac-terragrunt.md](05-iac-terragrunt.md) | Why Terragrunt, the persistent `_global` layer, repository layout, `root.hcl`, `env.hcl`, stacks with dependencies, module versioning | Writing or changing anything in `terraform/` |
| [06-deployment-control.md](06-deployment-control.md) | The deployment list and sizing, Demo vs Enterprise sizing, excluding stacks, apply rules per environment, daily commands | Adding or removing a stack, changing the profile, apply workflows, `up.sh` / `down.sh` |
| [07-testing.md](07-testing.md) | Test levels, module tests, Conftest plan policies, integration, smoke, drift and load tests | Writing any module, any CI workflow, any policy rule |
| [08-deployment-workflow.md](08-deployment-workflow.md) | How changes reach Azure and Kubernetes: Terragrunt/ArgoCD ownership split, cluster-secret bridge, app of apps, image mirror, where each job runs, teardown order | Anything in `gitops/`, ArgoCD bootstrap or cluster registration, CI workflows, promotion, teardown |

**Delivery and workload**

| File | What it covers | Read when |
| --- | --- | --- |
| [09-delivery-workflow.md](09-delivery-workflow.md) | Azure DevOps Boards, MCP, the end-to-end change loop and its guardrails, six phases | Planning a phase, picking a ticket, opening a PR |
| [10-workload-contract.md](10-workload-contract.md) | What an application must provide; the data services contract; what Saleor needs | Helm releases, workload onboarding, adding a database module |
| [21-developer-experience.md](21-developer-experience.md) | Consumer-side view: golden path from empty repo to prod, workload contract summary, self-service surface, platform-owns vs team-owns boundary, worked examples | Onboarding a new team, writing the service template, scoping what belongs in the template vs the platform repo |

**Security and operations**

| File | What it covers | Read when |
| --- | --- | --- |
| [11-security.md](11-security.md) | Entra ID, security layers in Azure and Kubernetes, three attack paths, posture, gaps closed per phase, accepted risks | Identity, access, PIM, network policy, admission policy, secrets, supply chain, GitHub hardening, any security review |
| [12-observability.md](12-observability.md) | Azure Monitor for Azure resources, self-hosted stack for Kubernetes; Grafana on mgmt cluster, Azure Managed Grafana target; alerting split, migration path | Anything about monitoring, logging, alerting, diagnostic settings, dashboards, the `04-observability` and `_global/monitoring` stacks |
| [13-storage-backup-dr.md](13-storage-backup-dr.md) | Region choice, data inventory and tiers, recovery targets, protection per data store, DR with hub-dr and prod-dr, on-premises copy, restore tests | Any data store, backup setting, storage account, region choice, DR drill or runbook |
| [14-cost-estimate.md](14-cost-estimate.md) | Cost per hour and per session, 24/7 Demo breakdown, build scenarios, FinOps practice, 24/7 Enterprise reference cost | Choosing a SKU or tier, changing the profile, any change expected to move cost by more than ~20% |

**Enterprise and extensions**

| File | What it covers | Read when |
| --- | --- | --- |
| [15-data-platform.md](15-data-platform.md) | Enterprise Edition data platform: Fabric mirroring from PostgreSQL, OneLake, Purview, network path, failure modes, cost | Only when discussing analytics or Enterprise Edition components |
| [16-automated-remediation.md](16-automated-remediation.md) | Alert routing, AI-assisted investigation, what the agent may do (Enterprise Edition component) | Only when discussing Enterprise Edition components |
| [17-roadmap-extensions.md](17-roadmap-extensions.md) | SRE practice and toil reduction (Base Edition), Enterprise Edition components: Arc, GPU, air-gapped | Phase 6 or Enterprise Edition component questions |

**Tooling and project management**

| File | What it covers | Read when |
| --- | --- | --- |
| [18-claude-code-setup.md](18-claude-code-setup.md) | Working agreement, `CLAUDE.md`, path rules, MCP, Claude's identity, permissions, hooks, commands, review agents | Changing the Claude Code setup itself |
| [19-portfolio-delivery-plan.md](19-portfolio-delivery-plan.md) | Phases and releases, what makes the repository skimmable | Closing a phase, writing a walkthrough, release notes |
| [20-kickoff-prompt.md](20-kickoff-prompt.md) | The prompt that starts the build, with the full condensed rule set | Pasted once at the start; read again only to check a convention |

## What to read per phase

Always read this index first. Files marked **core** are needed for the phase's main work; the others only for the tasks named.

| Phase | Core files | Also, for specific tasks |
| --- | --- | --- |
| 1. Foundation (v0.1) | 05, 06, 07, 09, 08, 11, 13, bootstrap | 02 for OIDC identities and resource group naming; 18 when setting up `.claude/`; 14 for budgets |
| 2. Governance (v0.2) | 04, 02, 05, 11, 13 | 07 for policy tests; 12 for security alerts |
| 3. Hub and first cluster (v0.3) | 01, 03, 05, 06, 07, 08, 12, 11, 13 | 04 for hybrid DNS, forced egress and AKS operations; 02 for scoped identities |
| 4. Workload live in dev (v0.4) | 10, 05, 07, 08, 12, 11, 13 | 01 for service choices; 06 when adding stacks to the dev list |
| 5. Promotion (v0.5) | 06, 08, 01, 10, 11, 13 | 04 for the gated apply workflow; 07 for prod policy rules; 14 before adding prod stacks |
| 6. SRE and operations (v0.6) | 17, 14, 12, 11, 13 | 04 for should-have components (Defender, DR, cost governance); 07 for the load test |
| Enterprise Edition (not built) | 01 for the component catalog; 17, 16, 12, 15 for the extensions; enterprise-components.md for each component's playbook | Read only to answer a design question or draft an ADR that adds an Enterprise Edition component |
| Any phase, at release | 19 | 14 for the cost page |

## For Claude Code

Read this index first, then only the files listed for the current phase or task in the tables above. Do not read the whole folder. If a task touches a topic not listed for its phase, look it up in the file table and read that one file. This folder lives at `docs/architecture/` in the repository.

### Keeping this folder useful

- One topic per file. A new topic gets a new numbered file and a row in both tables above, in the same PR.
- Keep each file under about 300 lines. When a file grows past that, split it, as was done for 05 and 06.
- Link between files with relative links, e.g. `[Testing](07-testing.md)`, never by copying content. One fact lives in one place.
- Decisions made during the build go into `docs/adr/`, not into these files. Update a file here only when the design itself changes, and only after the engineer has decided the change.
- The portfolio page (`mmrajput/project-portfolio/projects/azure-platform-engineering/index.html`) carries its data in arrays at the bottom of the file (components, phases, steps). When 01, 10, 09, 19, 14, 08 or 15 changes a component, a phase or a price, update those arrays in the portfolio repo in the same PR cycle.
- Do not import these files into `CLAUDE.md` with `@`: imported files load into every session, which is the cost this split avoids.

# Azure Platform Engineering

For project status and an introduction, see the [repository README](../../README.md).

## Files

**Foundation — read these before anything else**

| File | What it covers | Read when |
| --- | --- | --- |
| [00-requirements.md](00-requirements.md) | Purpose, scope, reference customers, stakeholders, FR, NFR, CR, OR, CON — the traceability yardstick | Before any design decision, ADR, or review finding |
| [01-overview.md](01-overview.md) | Architecture diagram, building blocks mapped to Azure services, Cilium on AKS note | Starting any phase; deciding which Azure service fills a role |
| [02-subscription-model.md](02-subscription-model.md) | Enterprise subscription-per-environment pattern, single-subscription compensating controls | Identities, RBAC scopes, resource group naming, policy scope, budgets |
| [03-networking.md](03-networking.md) | Hub-and-spoke topology, address space allocation, subnet design, peering, outbound egress, DNS resolution, NSGs, private endpoints | Anything touching VNets, subnets, private endpoints, DNS, Bastion, Firewall, or App Gateway for Containers |
| [04-governance-enterprise-layer.md](04-governance-enterprise-layer.md) | Management groups, Azure Policy assignments, PIM, GitHub Actions with OIDC, AKS day-two operations | Governance, access, networking and egress, AKS day-two settings |
| [glossary.md](glossary.md) | Requirement prefixes (FR, NFR, CR, OR, CON), ID schemes (ADR, TB, TM, SA, AB#), bootstrap steps B1–B10, platform terms and acronyms | Meeting an ID, step name or acronym you do not recognize |
| [bootstrap.md](bootstrap.md) | First-time manual order on a fresh tenant: tenant sign-up, break-glass, state account, `_global/*`, policy propagation wait | **On a fresh tenant only.** Never during a normal session |
| [enterprise-components.md](enterprise-components.md) | Per-component playbook for every Enterprise Edition component, including its state and subscription bootstrap | **Only when adding an Enterprise Edition component for a real customer.** Status: designed, not yet executed |

**IaC and deployment machinery**

| File | What it covers | Read when |
| --- | --- | --- |
| [05-iac-terragrunt.md](05-iac-terragrunt.md) | Why Terragrunt, the persistent `_global` layer, repository layout, `root.hcl`, `env.hcl`, stacks with dependencies, module versioning | Writing or changing anything in `terraform/` |
| [06-deployment-control.md](06-deployment-control.md) | The deployment list and sizing per edition, excluding stacks, apply rules per environment, daily commands | Adding or removing a stack, apply workflows, `up.sh` / `down.sh` |
| [07-testing.md](07-testing.md) | Test levels, module tests, Conftest plan policies, integration, smoke, drift and load tests | Writing any module, any CI workflow, any policy rule |
| [08-deployment-workflow.md](08-deployment-workflow.md) | How changes reach Azure and Kubernetes: Terragrunt/ArgoCD ownership split, cluster-secret bridge, app of apps, image mirror, where each job runs, teardown order | Anything in `gitops/`, ArgoCD bootstrap or cluster registration, CI workflows, promotion, teardown |
| [../diagrams/infrastructure-deployment-workflow.md](../diagrams/infrastructure-deployment-workflow.md) | Three diagrams (Base Edition only): end to end, who applies what with which identity, one session in order. A summary of 05, 06, 08 and bootstrap; those files win if they disagree | A quick overview before reading the files above; update it in the same PR when a change alters who applies what, where a job runs, or the session order |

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
| [security-controls.md](security-controls.md) | Security control register: one row per control with status, location and evidence | Checking what is built, planned or accepted; closing a phase; any security review |
| [22-threat-model.md](22-threat-model.md) | STRIDE threat register across 15 trust boundaries; data flow diagrams; gaps; creation-time findings | Any security review, compliance audit (CR-02/CR-03/CR-05), adding a trust boundary, changing network segmentation or identity flows |
| [12-observability.md](12-observability.md) | Azure Monitor for Azure resources, self-hosted stack for Kubernetes; Grafana on mgmt cluster, Azure Managed Grafana target; alerting split, migration path | Anything about monitoring, logging, alerting, diagnostic settings, dashboards, the `04-observability` and `_global/monitoring` stacks |
| [13-storage-backup-dr.md](13-storage-backup-dr.md) | Region choice, data inventory and tiers, recovery targets, protection per data store, DR with hub-dr and prod-dr, on-premises copy, restore tests | Any data store, backup setting, storage account, region choice, DR drill or runbook |
| [14-cost-estimate.md](14-cost-estimate.md) | Cost per hour and per session, 24/7 Base Edition breakdown, build scenarios, FinOps practice, per-Enterprise-Edition-component add-on costs | Choosing a SKU or tier, any change expected to move cost by more than ~20% |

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
| [19-delivery-plan.md](19-delivery-plan.md) | Phases and releases, what each release contains | Closing a phase, writing a walkthrough, release notes |
| [20-kickoff-prompt.md](20-kickoff-prompt.md) | The prompt that starts the build, with the full condensed rule set | Pasted once at the start; read again only to check a convention |
| [../runbook/](../runbook/) | Known issues and fixes encountered during the build, indexed by area | Before reproducing any phase on a new tenant |

## What to read per phase

Always read this index first. Files marked **core** are needed for the phase's main work; the others only for the tasks named.

| Phase | Core files | Also, for specific tasks |
| --- | --- | --- |
| 1a. Repo and state (v0.1.0-a) | 05, 07, 09, 18, bootstrap | 06 for stack layout |
| 1b. Foundation (v0.1.0-b) | 05, 06, 07, 08, 11, 13 | 02 for OIDC identities and resource group naming; 14 for budgets |
| 2. Governance (v0.2) | 04, 02, 05, 11, 13 | 07 for policy tests; 12 for security alerts |
| 3. Hub and first cluster (v0.3) | 01, 03, 05, 06, 07, 08, 12, 11, 13 | 04 for hybrid DNS, forced egress and AKS operations; 02 for scoped identities |
| 4. Workload live in dev (v0.4) | 10, 05, 07, 08, 12, 11, 13 | 01 for service choices; 06 when adding stacks to the dev list |
| 5. Promotion (v0.5) | 06, 08, 01, 10, 11, 13 | 04 for the gated apply workflow; 07 for prod policy rules; 14 before adding prod stacks |
| 6. SRE and operations (v0.6) | 17, 14, 12, 11, 13 | 04 for should-have components (Defender, DR, cost governance); 07 for the load test |
| Enterprise Edition (not built) | 01 for the component catalog; 17, 16, 12, 15 for the extensions; enterprise-components.md for each component's playbook | Read only to answer a design question or draft an ADR that adds an Enterprise Edition component |
| Any phase, any design decision or ADR | 00 | — |
| Any security review, trust-boundary change, compliance audit | 11, 22 | — |
| Any phase, at release | 19 | 14 for the cost page |


# Azure Platform Engineering

An application-agnostic Azure platform for regulated enterprises, built with production practices at sandbox scale using Terraform, Terragrunt, ArgoCD and GitHub Actions, with the work tracked in Azure DevOps Boards.

## Status

Design complete (`v0.0-design`): requirements, 17 ADRs and threat model accepted; SA review triage closed. Only the Terraform state backend is deployed so far (phase 1a); nothing else runs in Azure yet.

Phase 1a (`v0.1.0-a`) is built: the state backend, repository CI and release automation are in place. The tag follows when the release PR from release-please is merged. See the [walkthrough](docs/walkthrough/phase-1a.md) and the [delivery plan](docs/architecture/19-delivery-plan.md) for what each release contains.

RTO, RPO, latency and load figures in the design docs are targets; none have been measured.

## At a glance

| Topic | | Doc |
| --- | --- | --- |
| Scope | Governed Azure platform (AKS, Key Vault, PostgreSQL, ACR, Blob) with a GitOps delivery path for containerized workloads | [Requirements](docs/architecture/00-requirements.md) |
| Load targets | 500 req/s catalog / 50 req/s cart and checkout normal; 5–10× peak — Enterprise Edition, design target, not yet measured | [NFR-04](docs/architecture/00-requirements.md) |
| Availability | No SLO in Base Edition; 99.9% target in Enterprise Edition | [NFR-01](docs/architecture/00-requirements.md) |
| Edition model | Base Edition: built end to end in a sandbox subscription. Enterprise Edition: documented, built per customer requirement. | [ADR 0001](docs/adr/0001-base-and-enterprise-editions.md) |
| Runtime | Private AKS with Cilium; ArgoCD GitOps; West Europe primary + North Europe DR for customer deployments; the sandbox runs in Sweden Central | [ADR 0013](docs/adr/0013-primary-region.md), [Overview](docs/architecture/01-overview.md) |
| IaC and GitOps | Terraform + Terragrunt own the Azure API; ArgoCD owns the Kubernetes API; one owner per object, never both | [IaC](docs/architecture/05-iac-terragrunt.md), [Workflow](docs/architecture/08-deployment-workflow.md) |
| Security and compliance | DORA, NIS2, BSI C5, IT-Grundschutz, DSGVO mapped; 15 trust boundaries; 3 open gaps, all phase 4 | [Security](docs/architecture/11-security.md), [Threat model](docs/architecture/22-threat-model.md) |
| Cost | ~€1.27/hr, ~€13/session; €500 hard project budget; persistent layer €3–8/month | [Cost estimate](docs/architecture/14-cost-estimate.md) |

## Architecture overview

Base Edition only. For the full layout including Enterprise Edition components, see [Architecture Overview](docs/architecture/01-overview.md).

```mermaid
flowchart LR
    USERS([Shoppers])
    ADMINS([OPS / Developers<br/>Entra ID + MFA])

    subgraph GLOBAL[Persistent layer]
        direction TB
        GOV[Policy · PIM · identities<br/>Log Analytics]
    end

    subgraph HUB[Hub]
        direction TB
        BAS[Azure Bastion]
        SHARED[Key Vault · ACR · runner]
        ARGO[ArgoCD]
        OBS[Prometheus · Grafana<br/>Loki · Tempo]
    end

    subgraph PROD[Prod spoke]
        direction TB
        AGC[App Gateway for Containers]
        PAKS[AKS + Cilium<br/>reference workload]
        PDATA[PostgreSQL · Redis · Blob]
        AGC --> PAKS --> PDATA
    end

    subgraph DEV[Dev spoke]
        DAKS[AKS + PostgreSQL]
    end

    USERS --> AGC
    ADMINS --> BAS
    ARGO -->|GitOps| PROD
    ARGO -->|GitOps| DEV

    classDef hub fill:#e7f1fb,stroke:#3b82f6
    classDef prod fill:#e5f4e4,stroke:#16a34a
    classDef dev fill:#f9eeda,stroke:#d97706
    classDef glob fill:#f0efec,stroke:#57534e
    class HUB hub
    class PROD prod
    class DEV dev
    class GLOBAL glob
```

## Key decisions

The ADRs a lead is likely to challenge first, with the core trade-off.

| ADR | Decision | Trade-off |
| --- | --- | --- |
| [0001 — Edition model](docs/adr/0001-base-and-enterprise-editions.md) | Two editions, set by tag. Base Edition is built; Enterprise Edition is documented and built per customer. | Enterprise components are not built or tested in this repository. |
| [0010 — Delivery scope](docs/adr/0010-delivery-scope.md) | Live build stops after phase 4; phases 5–6 are design and one recorded walkthrough. | No continuously running prod environment to demonstrate on-demand. |
| [0011 — Session-based environments](docs/adr/0011-hub-rebuilt-per-session.md) | Hub and clusters rebuilt per session; only `_global` persists between sessions. | 30–40 min `up.sh` startup cost per session; accepted against the €500 project budget. |
| [0013 — Primary region](docs/adr/0013-primary-region.md) | West Europe (Netherlands) primary + North Europe (Ireland) DR. | Data not in Germany. Germany West Central is the documented variant; it has prerequisites (quota, restricted DR region). |
| [0002 — Prod approval gate](docs/adr/0002-prod-approval-gate.md) | No required reviewer on the prod GitHub environment in Base Edition; PR review on `main` is the one checkpoint. | No second-human check. Required reviewers come back on at the first team member as a repository-settings change. |
| [0005 — Secrets delivery](docs/adr/0005-secrets-delivery-csi-not-eso.md) | Secrets Store CSI driver (AKS add-on), not External Secrets Operator. | No cluster-wide reconciler; no non-Azure secret backends. CSI fails loud on a missing secret; ESO would silently serve stale data. |
| [0015 — Encryption at host](docs/adr/0015-aks-encryption-at-host.md) | Encryption at host enabled on every AKS node pool from day one (platform-managed keys). | Creation-time-fixed: enabling it later requires a node pool rebuild. No cost with platform-managed keys. |
| [0016 — Sandbox region](docs/adr/0016-sandbox-region-sweden-central.md) | The sandbox runs in Sweden Central; ADR 0013 stays the default for customer deployments. | The free trial subscription cannot create resources in West Europe. Needs a budget-control ADR when the trial is upgraded to pay-as-you-go. |

## Security and compliance

Defense in depth across Azure and Kubernetes: each layer assumes the one outside it can fail. Identity, governance, network isolation, supply-chain security and workload hardening are all designed; detection and response is basic in Base Edition (security alerts and a runbook; no SIEM). The compliance mapping in [Security](docs/architecture/11-security.md) covers DORA, NIS2/KRITIS, BSI C5:2020, IT-Grundschutz and DSGVO; no certification is claimed. Base Edition provides design evidence for each control; Enterprise Edition components (CMK, Sentinel) close the remaining gaps.

The [threat model](docs/architecture/22-threat-model.md) covers 15 trust boundaries and 52 entries across the full stack. Three gaps are open: TM-48 (dashboard internet exposure), TM-50 (Redis authentication), TM-52 (Helm chart integrity) — all scheduled for phase 4. It is the platform team's risk treatment record for ISO 27001 (CR-02), DORA ICT risk management (CR-03) and NIS2 Art. 21 (CR-05).

GitHub repository hardening was applied on 2026-12-09 and is documented in [Security](docs/architecture/11-security.md). Vulnerability reporting is in [SECURITY.md](SECURITY.md).

## How we work

Work is ticket-driven: Azure DevOps Boards → branch (`feature/AB<id>-name`) → PR (description contains `Fixes AB#<id>`) → CI checks → self-review → merge → verify → close the work item. See the [delivery workflow](docs/architecture/09-delivery-workflow.md) for the full loop.

**Review rule (CON-04):** one engineer today; every change goes through a PR with green checks and a self-review. A required second-CODEOWNER approval comes on at the first team member as a repository-settings change. Claude Code proposes, implements and opens PRs; it never merges, applies infrastructure or decides architecture. See [Claude Code setup](docs/architecture/18-claude-code-setup.md).

**Quality gates:** every pull request runs `check_docs` (links, tone, trace), the Mermaid check, `hcl fmt`, `hcl validate`, `fmt`, `tflint`, `checkov`, `terraform test` and `conftest verify` in the `docs` and `terraform` workflows, and branch protection requires them. `conftest verify` has nothing to check until the first policy rule lands in phase 2.

## Repository map

```
docs/
  architecture/   architecture index and 25 topic files
  adr/            17 Architecture Decision Records (ADR 0001–0017)
  review/         SA review record, triage and phase step-back reviews
  walkthrough/    one walkthrough per released phase
  slo/            SLO results and game-day postmortems (from phase 6)
  cost/           per-session cost log
terraform/        Terraform modules and Terragrunt live stacks (from phase 1a)
gitops/           ArgoCD app of apps and per-cluster manifests (from phase 3)
scripts/docs/     check_docs.py quality-gate script
.github/          CI workflow definitions (from phase 1a)
.claude/          Claude Code settings, permissions and hooks
```

## Reading paths

**10 minutes** — [Requirements](docs/architecture/00-requirements.md) · [ADR index](docs/adr/) · [Delivery plan](docs/architecture/19-delivery-plan.md)

**30 minutes** — above, then [Architecture overview](docs/architecture/01-overview.md) · [Security](docs/architecture/11-security.md) · [Cost estimate](docs/architecture/14-cost-estimate.md) · [Deployment workflow](docs/architecture/08-deployment-workflow.md)

**Reviewing security** — [Security](docs/architecture/11-security.md) · [Threat model](docs/architecture/22-threat-model.md) · [Compliance requirements](docs/architecture/00-requirements.md) (§6) · [Overview](docs/architecture/01-overview.md) for trust-boundary context

**Reviewing cost** — [Cost estimate](docs/architecture/14-cost-estimate.md) · [Delivery scope](docs/adr/0010-delivery-scope.md) · [Deployment control](docs/architecture/06-deployment-control.md)

## Getting started

Nothing is runnable at `v0.0-design`. See [`bootstrap.md`](docs/architecture/bootstrap.md) for first-time prerequisites and the [delivery plan](docs/architecture/19-delivery-plan.md) for what phase 1a builds.

## About this project

Built by one engineer, this is a reference platform for regulated German companies on Azure, designed and documented as an internal platform team would build it. Work is AI-assisted with Claude Code under human architectural decisions; the working agreement is in `CLAUDE.md` and [doc 18](docs/architecture/18-claude-code-setup.md).

Base Edition is built end to end in a sandbox subscription with a [€500 budget](docs/architecture/14-cost-estimate.md); Enterprise Edition components are documented and built per customer requirement. The reference workload is Saleor, an open-source e-commerce application; the platform itself is application-agnostic.

This project is part of a broader portfolio. See the [portfolio project page](https://mmrajput.github.io/project-portfolio/projects/azure-platform-engineering/) for context.

## License

Apache License 2.0, see [LICENSE](LICENSE).

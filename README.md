# Azure Platform Engineering

A production-style Azure platform on AKS, built by one engineer with Terraform, Terragrunt, ArgoCD and GitHub Actions, with the work tracked in Azure DevOps Boards. Saleor, an open-source e-commerce app, is the reference workload; the platform runs any containerised application.

**Status: design complete, build starting.** The architecture and ADRs are in place; no Azure resources have been deployed yet. Phases are defined in [`docs/architecture/19-portfolio-delivery-plan.md`](docs/architecture/19-portfolio-delivery-plan.md).

## Status

| Part | Status |
| --- | --- |
| Hub and spoke network, private AKS with Cilium, ArgoCD GitOps, PostgreSQL, Blob, Key Vault, ACR, ingress through Application Gateway for Containers, signed images | Base Edition: planned (phases 3–4) |
| Management groups, Azure Policy, PIM, OIDC from GitHub, budgets, security alerts | Base Edition: planned (phases 1–2), in the persistent layer |
| Observability: Azure Monitor for Azure resources; Prometheus, Loki, Tempo and Grafana for Kubernetes; SLOs, load test, tested restores | Base Edition: planned (phases 3–6) |
| Azure Firewall, VPN Gateway, DNS Private Resolver, Front Door Premium with WAF, three availability zones, zone-redundant PostgreSQL, Azure Managed Redis, a QA environment, one subscription per environment | Enterprise Edition component: documented, built per customer requirement |
| Regional DR, on-premises backup copy, Azure Managed Grafana, Sentinel, remediation agent, Arc, GPU pool, data platform | Enterprise Edition component: documented, built per customer requirement |

The platform is created from code at the start of each working session and destroyed at the end. Base Edition costs about €1.27 per hour (€1.62 with Bastion and Defender on), roughly €13 per 10-hour session. This repository also documents every Enterprise Edition component a customer may need. Only a small persistent layer stays between sessions: the Terraform state, resource groups, identities, policy, budgets and one capped Log Analytics workspace.

## Repository layout

```
docs/
  architecture/   architecture index and 21 topic files (start here)
  adr/            Architecture Decision Records
  review/         architecture reviews and their findings
  slo/            SLO results and game-day postmortems
  cost/           per-session cost log
terraform/        Terraform modules and Terragrunt configuration
gitops/           ArgoCD app of apps and per-cluster manifests
.github/
  workflows/      GitHub Actions CI and apply workflows
```

The interactive architecture and delivery diagram lives on the [portfolio page](https://mmrajput.github.io/project-portfolio/projects/azure-platform-engineering/), not in this repository.

## Where to start

- **Architecture overview:** [`docs/architecture/README.md`](docs/architecture/README.md) — file index, phase table, and what to read per task
- **Interactive portfolio page:** [mmrajput.github.io/project-portfolio/projects/azure-platform-engineering](https://mmrajput.github.io/project-portfolio/projects/azure-platform-engineering/) — Architecture map, Infrastructure & GitOps, Delivery Workflow, Developer Experience, Security, Observability and Resilience tabs; source at [`mmrajput/project-portfolio`](https://github.com/mmrajput/project-portfolio/tree/main/projects/azure-platform-engineering)
- **Cost estimate:** [`docs/architecture/14-cost-estimate.md`](docs/architecture/14-cost-estimate.md)
- **Delivery plan:** [`docs/architecture/19-portfolio-delivery-plan.md`](docs/architecture/19-portfolio-delivery-plan.md)

## For Claude Code

Read `docs/architecture/README.md` first, then only the files listed for the current phase or task. Do not read the whole folder. The working agreement and permission model are in `docs/architecture/18-claude-code-setup.md`.

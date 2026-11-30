# Azure Platform Engineering

A production-style Azure platform on AKS, built by one engineer with Terraform, Terragrunt, ArgoCD and GitHub Actions, with the work tracked in Azure DevOps Boards. Saleor, an open-source e-commerce app, is the reference workload; the platform runs any containerised application.

## Status

| Part | Status |
| --- | --- |
| Hub and spoke network, private AKS with Cilium, ArgoCD GitOps, PostgreSQL, Blob, Key Vault, ACR, ingress through Application Gateway for Containers, signed images | Demo: built |
| Management groups, Azure Policy, PIM, OIDC from GitHub, budgets, security alerts | Demo: built, in the persistent layer |
| Observability: Azure Monitor for Azure resources; Prometheus, Loki, Tempo and Grafana for Kubernetes; SLOs, load test, tested restores | Demo: built |
| Azure Firewall, VPN Gateway, DNS Private Resolver, Front Door Premium with WAF, three availability zones, zone-redundant PostgreSQL, Azure Managed Redis, a QA environment, one subscription per environment | Enterprise: documented, never deployed |
| Regional DR, on-premises backup copy, Azure Managed Grafana, Sentinel, remediation agent, Arc, GPU pool, data platform | Enterprise: documented, never deployed |

The platform is created from code at the start of each working session and destroyed at the end. The Demo costs about €1.27 per hour (€1.62 with Bastion and Defender on), roughly €13 per 10-hour session. Only a small persistent layer stays between sessions: the Terraform state, resource groups, identities, policy, budgets and one capped Log Analytics workspace.

## Repository layout

```
docs/
  architecture/   architecture index and 20 topic files (start here)
  adr/            Architecture Decision Records
  slo/            SLO results and game-day postmortems
  cost/           per-session cost log
diagram/
  index.html      interactive architecture and delivery diagram (open in any browser)
terraform/        Terraform modules and Terragrunt configuration
gitops/           ArgoCD app of apps and per-cluster manifests
.github/
  workflows/      GitHub Actions CI and apply workflows
```

## Where to start

- **Architecture overview:** [`docs/architecture/README.md`](docs/architecture/README.md) — file index, phase table, and what to read per task
- **Interactive portfolio page:** [mmrajput.github.io/project-portfolio/projects/azure-platform-engineering](https://mmrajput.github.io/project-portfolio/projects/azure-platform-engineering/) — Architecture map, Infrastructure & GitOps, Delivery Workflow, Developer Experience, Security, Observability and Resilience tabs; source at [`mmrajput/project-portfolio`](https://github.com/mmrajput/project-portfolio/tree/main/projects/azure-platform-engineering)
- **Cost estimate:** [`docs/architecture/14-cost-estimate.md`](docs/architecture/14-cost-estimate.md)
- **Delivery plan:** [`docs/architecture/19-portfolio-delivery-plan.md`](docs/architecture/19-portfolio-delivery-plan.md)

## For Claude Code

Read `docs/architecture/README.md` first, then only the files listed for the current phase or task. Do not read the whole folder. The working agreement and permission model are in `docs/architecture/18-claude-code-setup.md`.

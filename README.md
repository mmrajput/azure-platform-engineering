# Azure Platform Engineering

An Azure platform on AKS, built with production practices (IaC, GitOps, policy-as-code and supply-chain security) at sandbox scale with Terraform, Terragrunt, ArgoCD and GitHub Actions, with the work tracked in Azure DevOps Boards. Saleor, an open-source e-commerce app, is the reference workload; the platform runs any containerized application.

## Status

| Part | Status |
| --- | --- |
| Design: requirements, 15 ADRs, threat model | Accepted (v0.0-design) |
| Management groups, Azure Policy, PIM, OIDC from GitHub, budgets, security alerts | Base Edition: planned (phases 1–2), in the persistent layer |
| Hub and spoke network, private AKS with Cilium, ArgoCD GitOps, PostgreSQL, Blob, Key Vault, ACR, ingress through Application Gateway for Containers, signed images | Base Edition: planned (phases 3–4) |
| Observability: Azure Monitor for Azure resources; Prometheus, Loki, Tempo and Grafana for Kubernetes; SLOs, load test, tested restores | Base Edition: planned (phases 3–6) |
| Azure Firewall, VPN Gateway, DNS Private Resolver, Front Door Premium with WAF, three availability zones, zone-redundant PostgreSQL, Azure Managed Redis, a QA environment, one subscription per environment | Enterprise Edition component: documented, built per customer requirement |
| Regional DR, on-premises backup copy, Azure Managed Grafana, Sentinel, remediation agent, Arc, GPU pool, data platform | Enterprise Edition component: documented, built per customer requirement |

The platform is created from code at the start of each working session and destroyed at the end. Base Edition costs about €1.27 per hour (€1.62 with Bastion and Defender on), roughly €13 per 10-hour session. Only a small persistent layer stays between sessions: the Terraform state, resource groups, identities, policy, budgets and one capped Log Analytics workspace.

## About this project

Built by one engineer, this is a reference platform for regulated German companies on Azure, designed and documented as an internal platform team would build it. Work is AI-assisted with Claude Code under human architectural decisions — the working agreement is in `CLAUDE.md` and [doc 18](docs/architecture/18-claude-code-setup.md).

Base Edition is built end to end in a sandbox subscription with a €500 budget; Enterprise Edition components are documented and built per customer requirement. See [ADR 0001](docs/adr/0001-base-and-enterprise-editions.md) for the edition model and [ADR 0010](docs/adr/0010-delivery-scope.md) for the delivery scope.

## Repository layout

```
docs/
  architecture/   architecture index and 25 topic files (start here)
  adr/            Architecture Decision Records (15 decisions)
  review/         review record (triage, spikes)
  slo/            SLO results and game-day postmortems (filled from phase 6)
  cost/           per-session cost log (filled from phase 4)
terraform/        Terraform modules and Terragrunt configuration
gitops/           ArgoCD app of apps and per-cluster manifests
.github/
  workflows/      GitHub Actions CI and apply workflows
```

## Where to start

- **Requirements:** [`docs/architecture/00-requirements.md`](docs/architecture/00-requirements.md) — scope, stakeholders, functional and non-functional requirements, the traceability yardstick
- **ADR index:** [`docs/adr/`](docs/adr/) — 15 architecture decision records
- **Threat model:** [`docs/architecture/22-threat-model.md`](docs/architecture/22-threat-model.md) — STRIDE register across 15 trust boundaries
- **Compliance mapping:** [`docs/architecture/11-security.md`](docs/architecture/11-security.md) — security layers, compliance requirements, accepted risks
- **Architecture overview:** [`docs/architecture/README.md`](docs/architecture/README.md) — file index, phase table, and what to read per task
- **Cost estimate:** [`docs/architecture/14-cost-estimate.md`](docs/architecture/14-cost-estimate.md)
- **Delivery plan:** [`docs/architecture/19-delivery-plan.md`](docs/architecture/19-delivery-plan.md)

## License — Apache License 2.0, see [LICENSE](LICENSE).

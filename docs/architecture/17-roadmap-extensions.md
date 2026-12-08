# Roadmap: SRE Practice and Enterprise Edition Extensions

*Owner: Platform team · Status: planned · ADRs: — · Requirements: —*

The SRE practice (rows 1–2) is **Base Edition**, built in phase 6. All other items are **Enterprise Edition components**: built per customer requirement, preceded by an ADR. See [Enterprise Components](enterprise-components.md) for the per-component playbook.

| # | Item | Edition | What it contains | Why it is needed at scale |
| --- | --- | --- | --- | --- |
| 1 | SRE practice | Base Edition: phase 6 | SLOs and error budgets for checkout and API, burn-rate alerts, runbooks, a k6 load test, one game-day with a sample postmortem | |
| 2 | Toil reduction | Base Edition: phase 6 | An evening leftover-resources check that alerts when anything outside the persistent layer is still running, drift plans before every teardown, automated certificate and secret rotation, a day-2 operations guide | |
| 3 | Managed Grafana | Enterprise Edition component | Azure Managed Grafana in the hub resource group, outside the hub VNet, with Azure Monitor and self-hosted data sources over a managed private endpoint (steps in [Observability](12-observability.md)) | On-call needs dashboards that survive the failure of the cluster they watch |
| 4 | Automated remediation | Enterprise Edition component | Runbook automation and an AI agent behind a policy check, as in [Automated Remediation](16-automated-remediation.md) | Pays off once on-call handles many incidents a month |
| 5 | Azure Arc and fleet management | Enterprise Edition component | On-prem or edge clusters registered with Azure Arc, managed from the same GitOps repository, drift detection and version reporting | Companies with factories, shops or branch sites run many clusters outside Azure |
| 6 | Air-gapped delivery | Enterprise Edition component | The image mirror extended to Helm charts, an offline install bundle, a documented disconnected install | Regulated and defence customers run sites with no internet access |
| 7 | GPU node pool | Enterprise Edition component | Scale-to-zero GPU pool with a model-serving workload, GPU cost dashboard | AI features need GPU capacity that is shared and cost-controlled |
| 8 | Data platform | Enterprise Edition component | Fabric mirroring from prod PostgreSQL into OneLake over a VNet data gateway, a bronze/silver/gold lakehouse, Power BI, Purview Unified Catalog; design and reasoning in [Data Platform](15-data-platform.md) | Analytics must not run against the production database |

## Phase 6 done when

| Item | Acceptance criterion |
| --- | --- |
| SLOs and burn-rate alerts | SLOs defined for checkout and API; burn-rate alerts wired into Alertmanager |
| Runbooks and postmortem template | Published in `docs/runbooks/`; postmortem template in `docs/postmortem-template.md` |
| Load test and game-day | k6 test run against dev; one game-day completed; postmortem written and merged |
| Leftover-resources check | Evening check automated; alert fires if anything outside the persistent layer is still running |

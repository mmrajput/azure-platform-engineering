---
glob: ["gitops/addons/observability/**", "terraform/modules/monitoring/**", "terraform/modules/alerts/**", "terraform/live/hub/04-observability/**"]
---

# Observability rules

- Azure Monitor metrics and Log Analytics for Azure resources; Prometheus, Loki, Tempo and Grafana on the management cluster for Kubernetes and workloads. Never mix the two sides.
- Never use Azure Monitor managed service for Prometheus or Container Insights — they duplicate the self-hosted stack and charge per sample or per GB.
- Every Azure resource module creates a diagnostic setting pointing at the persistent Log Analytics workspace ID passed in from a `_global/monitoring` dependency. The workspace is persistent; never create a second one.
- The daily cap on the Log Analytics workspace starts at 1 GB. Never raise it without updating the cost estimate in `docs/architecture/14-cost-estimate.md`.
- Alert rules live in Terraform (`terraform/modules/alerts/`) or in Alertmanager config in `gitops/`. Never create alert rules in Grafana — they would be lost on the next cluster teardown.
- Dashboards are JSON files committed to `gitops/addons/observability/grafana/dashboards/`. Never create dashboards manually in Grafana.
- Alloy runs as an agent in every cluster and ships metrics to Prometheus, logs to Loki and traces to Tempo on the management cluster. Spokes send over the hub VNet peering.
- Loki and Tempo persist data to Blob Storage across teardowns. Prometheus is session-scoped (no remote-write in Base Edition). Do not add remote-write without an ADR.

# Developer Experience

The platform is a product. Its users are product teams shipping services on it. This document answers one question from their side: *what does using this platform feel like for a team?*

The other architecture docs describe how the platform is built, operated and secured. This one describes the consumer surface: the golden path for shipping a service, the contract every workload must meet, the self-service capabilities available without the platform team in the loop, and the explicit boundary between what the platform owns and what the team owns.

- [Golden path: from empty repo to prod](#golden-path-from-empty-repo-to-prod)
- [Workload contract](#workload-contract)
- [Self-service surface](#self-service-surface)
- [Abstraction boundary](#abstraction-boundary)
- [Worked examples](#worked-examples)

## Golden path: from empty repo to prod

Six steps. None of them requires a ticket to the platform team; policies, templates and ArgoCD do the enforcement.

### 1. Scaffold *(new service only, once per repo)*

```bash
gh repo create <org>/<service> \
  --template <org>/platform-service-template \
  --private --clone
```

> **Status — planned, not built.** `platform-service-template` and the `platform-chart` Helm library chart described below do not exist yet. They land in **phase 4** alongside the first consuming service (Saleor on this project; a greenfield team's service in an Enterprise Edition customer deployment). Until then, a Saleor-shaped chart lives directly under `gitops/workloads/saleor/chart/` without a shared base. The template and chart are tracked in [Portfolio Delivery Plan](19-portfolio-delivery-plan.md).

The new repository will contain:

- `Dockerfile` with a non-root UID, a minimal base image and a read-only root filesystem
- `charts/<service>/` with `Chart.yaml` depending on `platform-chart`, and a `values.yaml` with sensible overrides
- `.github/workflows/ci.yaml` running Trivy, Syft, Cosign, Conftest and Kyverno CLI, with OIDC auth to ACR
- `.github/workflows/release.yaml` signing and pushing the image on tag
- `docs/slo/<service>.yaml` with placeholders for SLO definition and burn-rate alerts
- `k6/smoke.js` as the starting point for load tests
- `README.md` with the repo-level runbook

The template is itself under `CODEOWNERS` with the platform-engineering team as owner, versioned, and updated by pull request. Teams never start from an empty repository.

**For updates to an existing service, skip to step 2.**

See also: [`08-deployment-workflow.md`](08-deployment-workflow.md) for how the workflow pins actions and uses OIDC; [`09-delivery-workflow.md`](09-delivery-workflow.md) for who signs what.

### 2. Push

First commit triggers CI:

- Trivy scans the Dockerfile and locks for CVEs above a configured threshold
- Syft generates an SBOM attached to the image
- Docker build with reproducible flags
- `cosign sign --keyless` using the GitHub Actions OIDC identity
- Image pushed to ACR by digest; tags are informational only
- SARIF scan results uploaded to GitHub Security
- SLSA level 2 build provenance attestation attached

No credentials stored anywhere. OIDC federation handles ACR and Azure auth. Full detail in [`11-security.md`](11-security.md) under supply-chain controls.

### 3. Open a pull request

`gh pr create` (or any client) triggers the PR workflow:

- `terraform fmt` and `validate` on any infra changes
- `terragrunt plan` against the target environment
- `conftest test` on the plan JSON against the policy bundle in `policies/rego/`
- `kyverno-cli apply` on manifests against the bundle in `policies/kyverno/`
- `infracost diff` posted as a PR comment
- `terraform test` on any touched module

A failing policy blocks the PR before review. The engineer reviewing sees only green or fixable red.

### 4. Merge

Branch protection enforces required reviews via `CODEOWNERS` and all green checks. Merge triggers no further action in GitHub Actions for application-only changes — the next step belongs to ArgoCD.

ArgoCD's `ApplicationSet` for the `workloads` directory discovers the new chart from the repo pattern and syncs it to the dev cluster on its next poll (default 3 minutes; or `argocd app sync` for immediate).

Admission policies run:

- Signed image from ACR only (Kyverno `verify-images`)
- `resources.requests` and `limits` set (Kyverno)
- Non-root UID, no privileged, no host network, no host path (Kyverno)
- Required labels present: `team`, `service`, `environment`, `cost-center`, `version`

An image missing any of these never starts a pod.

### 5. Expose

The chart's `HTTPRoute` resource (Gateway API) is picked up by Application Gateway for Containers on sync. Cert-manager issues the TLS certificate. DNS is already private through the hub's Private DNS zones.

Default-deny `NetworkPolicy` still applies — the chart's `values.yaml` declares the explicit ingress and egress for the service. See `charts/platform-chart/templates/networkpolicy.yaml` for the shape.

### 6. Promote

Promotion is a pull request that moves the image digest from `values/dev.yaml` to `values/prod.yaml` in the workload's directory. There is no rebuild; the same signed artifact moves forward. The digest is the audit trail.

Prod syncs after an approval on the `prod` environment in GitHub (see [`06-deployment-control.md`](06-deployment-control.md) for gated promotion). A failing smoke test from the hub runner blocks the next promotion.

## Workload contract

Every workload must declare the following. Enforced at admission by Kyverno and Azure Policy, not reviewed by hand. For the full normative text, see [`10-workload-contract.md`](10-workload-contract.md); the summary below is what a team needs on day one.

### Build

- Image pulled from ACR only — Kyverno blocks every other registry
- Keyless Cosign signature + SLSA build provenance, verified at admission
- No `:latest` tags; `values/prod.yaml` must reference a digest

### Runtime

- `resources.requests` and `resources.limits` on every container
- Non-root UID; read-only root filesystem; drop `ALL` Linux capabilities
- Liveness and readiness probes on every container
- `PodDisruptionBudget` for any deployment with more than one replica

### Network and identity

- Namespaced `NetworkPolicy` declaring ingress and egress — default-deny applies otherwise
- Service exposed only via Gateway API `HTTPRoute`, never as `LoadBalancer`
- Workload Identity annotation (`azure.workload.identity/use: "true"`) — no service-account tokens, no connection strings in env
- Secrets referenced by name from Key Vault via Secrets Store CSI; the CSI mounts them at pod start

### Observability and cost

- Prometheus metrics endpoint at `/metrics` on the service port
- Structured JSON logs to stdout
- OTLP trace exporter configured to the in-cluster Alloy OTLP receiver
- SLO declared at `docs/slo/<service>.yaml`; alert rules generated from it
- Required labels on every object: `team`, `service`, `environment`, `cost-center`, `version`

## Self-service surface

What a team can do without opening a ticket. Every item here is backed by code or a template, not a page in a wiki.

| Capability | Mechanism | Lives at |
| --- | --- | --- |
| Create a new service | `gh repo create --template` | `<org>/platform-service-template` (planned, phase 4) |
| Compose infra | Vended Terragrunt modules | `modules/` in the platform repo; registered in the module catalog |
| Deploy new workload | ApplicationSet discovery | `gitops/applicationsets/workloads.yaml`; teams drop a chart under `gitops/workloads/<name>/` |
| Chart defaults | `platform-chart` library chart | `charts/platform-chart/` (planned, phase 4); service charts depend on it in `Chart.yaml` |
| Pre-flight checks | Same CLIs as CI | `terragrunt plan`, `conftest test`, `kyverno-cli apply` |
| Dashboards | Pre-built Grafana panels | Generated from required labels; team adds custom panels in its own folder |
| Alerting | SLO file → alert rules | `docs/slo/<service>.yaml` → `PrometheusRule` generated by Sloth at CI time ([ADR 0009](../adr/0009-slo-tool-sloth-and-saleor-instrumentation.md)) |
| Ticketing | Azure DevOps Boards MCP | Claude Code (or any MCP client) drafts work items under the right project |
| Cost preview | Infracost on every PR | Workflow runs `infracost diff` and comments |
| Secrets | Key Vault + Secrets Store CSI | Teams put secrets in a vault they own; chart references by name |

The intent is that for the normal case — ship a new service or update an existing one — nothing on the critical path requires the platform team to be synchronously involved.

## Abstraction boundary

Where platform responsibility ends and team responsibility begins. Nothing in between is undefined.

### Platform owns

- Landing zone: subscriptions, VNets, subnets, UDRs, firewall rules, private DNS, egress policy
- AKS clusters: node pools, Cilium, cluster autoscaler, KEDA, upgrades
- Platform add-ons: ArgoCD, Kyverno, cert-manager, Secrets Store CSI, external-dns, kube-prometheus-stack
- Observability stack: Prometheus, Loki, Tempo, Grafana, Alertmanager, Alloy
- Policy-as-code: Azure Policy and Kyverno bundles; signed-image enforcement; label requirements
- Managed PaaS: ACR, Key Vault, PostgreSQL Flexible Server, Blob, Application Gateway for Containers
- Delivery pipeline primitives: OIDC federation, environment gates, the hub runner, image signing infra
- Cost reporting (Infracost on PR, OpenCost in cluster), SLO scaffolding, DR primitives (Azure Backup for AKS, geo-backup for Postgres, Blob versioning)

### Team owns

- Service source code and `Dockerfile`
- Helm `values.yaml` for their service (per environment)
- SLO declaration at `docs/slo/<service>.yaml`
- Business-specific `NetworkPolicy` ingress and egress rules
- Database schema, migrations and seed data
- Custom Grafana panels and alert rules beyond the pre-built dashboard
- `k6` load-test scripts for their service
- Architecture Decision Records for service-level decisions

Anything outside these two lists is either explicitly joint (see below) or missing — and if missing, is a defect in the platform doc, not a grey area.

### Explicitly joint

- **Image build workflow.** The template provides it; the team may extend it for non-standard build steps. Any change to the workflow still has to keep CI green.
- **NetworkPolicy.** The platform ships default-deny and allows platform egress (observability, DNS, Key Vault); the team declares the service's own ingress and egress.
- **Dashboards.** The platform ships one dashboard per service, auto-populated from labels. The team adds its own panels in a separate folder; they are not overwritten on sync.

## Worked examples

### Saleor — the reference workload

Saleor is special because the upstream project does not publish a maintained Helm chart. For every other workload, the chart is in the workload repository and the platform repo contains only an ArgoCD `Application` pointing at it. For Saleor, both the chart and the `release-images` workflow (which imports an upstream tag, scans, signs and attests it like an in-house build) live in the platform repo.

A team adopting this platform after the fact would not have this quirk. See [`10-workload-contract.md`](10-workload-contract.md#saleor-specifically) for the full explanation.

### A new greenfield service — `recommendations`

Hypothetical: a team adds a `recommendations` microservice alongside Saleor.

1. **Scaffold:** `gh repo create <org>/recommendations --template <org>/platform-service-template`.
2. **Push:** add the service's Go code and a trivial handler. CI builds, signs and pushes the image on the first commit to `main`.
3. **Open a PR to the platform repo:** add `gitops/workloads/recommendations/` with the chart dependency pointing at the service's chart and a `values/dev.yaml`.
4. **Merge:** the `workloads` ApplicationSet discovers the new directory on the next sync.
5. **Expose:** the chart declares an `HTTPRoute` for `recommendations.<domain>`; no platform-repo change needed for routing.
6. **Promote:** when happy in dev, a PR flips `values/prod.yaml` to the dev image digest.

Total platform-team touches for this flow: zero, once the template is in place.

## Related documents

- [10 — Workload Contract](10-workload-contract.md) · normative text for what workloads must declare
- [08 — Deployment Workflow](08-deployment-workflow.md) · OIDC, runners, apply gating
- [09 — Delivery Workflow](09-delivery-workflow.md) · who signs what, who merges
- [06 — Deployment Control](06-deployment-control.md) · environment gates, promotion
- [12 — Observability](12-observability.md) · what the pre-built dashboards show
- [11 — Security](11-security.md) · admission, supply chain, Workload Identity

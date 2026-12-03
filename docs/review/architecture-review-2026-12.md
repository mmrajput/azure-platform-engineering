# Architecture review — December 2026

Layer-by-layer resolution of the 2026-11 critical review ([`2026-11-critical-review.md`](2026-11-critical-review.md)) plus any new findings from reading the design bottom-up. Every point from the 2026-11 review appears once in the findings index below with a verdict (agree, disagree, already handled) and its ID, so nothing from the old review gets lost.

Each finding has a severity (blocker, high, medium, low), the doc and section it touches, why it fails, the fix or ADR, and its cost impact. The fix lives in the docs or in `docs/adr/`; this file records *what* was found and *where* it was resolved.

Work order is bottom-up:

```
L1  Tenancy, management groups, subscriptions, landing zone, policy baseline
L2  Networking: hub/spoke, CIDR plan, private endpoints, DNS, egress, ingress
L3  Identity & access: Entra ID, workload identity, RBAC, break-glass, PIM
L4  IaC & state: Terragrunt structure, state backends, module versioning, pipeline identities, drift detection
L5  AKS cluster: node pools, upgrades, CNI, admission/policy, PSS
L6  Platform services: GitOps, secrets, cert-manager, ingress, registry
L7  Workload contract & deployment control
L8  CI/CD & supply chain security
L9  Observability, SLOs, alerting, on-call
L10 Backup, DR, storage
L11 Security posture & compliance mapping
L12 Cost, governance, data platform, roadmap
```

See [`progress.md`](progress.md) for the current step.

## Findings index

Status legend: `open` — not yet triaged; `fixed in docs` — resolved by a direct edit to `docs/architecture/`; `Proposed ADR NNNN` — resolved by a drafted ADR awaiting the engineer's decision; `fixed in Step 0` — resolved before the layer work started; `already handled` — the 2026-11 review point is already covered by the current design.

| ID | Severity | Layer | One-line finding | Source | Status |
| --- | --- | --- | --- | --- | --- |
| S0-01 | high | — | Both READMEs claimed `Demo: built` though the repo contained no code | 2026-11 headline | fixed in Step 0 |
| S0-02 | blocker | — | Repo had no Claude Code configuration (`CLAUDE.md`, `.claude/`, `.mcp.json`) | 2026-11 #6 | fixed in Step 0 |
| S0-03 | blocker | — | Claude permission ruleset contradicted the described plan-based flow and the `tests-integration` deny glob did not match | 2026-11 #5 | fixed in Step 0 |
| S0-04 | low | — | README claimed "20 topic files"; actual is 21; `diagram/index.html` referenced but missing | 2026-11 L.README | fixed in Step 0 |
| S0-05 | low | — | `block-prod.sh` positioned as a security boundary though it is bypassable (`bash -c`, `sh <(...)`) | 2026-11 L.block-prod | fixed in Step 0 (documented as guard, not boundary) |
| S0-06 | medium | — | Demo described as a throwaway demo in places, though it is a blueprint of the Enterprise design | prompt | fixed in Step 0 (01-overview re-worded; standing rule added to `CLAUDE.md`) |
| L1-01 | medium | L1 | State account policy exemption must exist before the state account; bootstrap order on a fresh tenant undocumented | 2026-11 M.state-bootstrap | open |
| L1-02 | medium | L1 | Azure Policy takes 5–30 min to take effect; sessions can apply before enforcement is live | 2026-11 M.policy-propagation | open |
| L2-01 | blocker | L2 | AKS private DNS zone owner contradicted between `03-networking.md` and `08-deployment-workflow.md` | 2026-11 #3 | open |
| L2-02 | medium | L2 | NAT Gateway cost trap; verify ACR/KV/storage take the private endpoint path, not NAT | 2026-11 M.nat-gateway | open |
| L2-03 | high | L2 | AGC + Django (Saleor) public-ingress contract missing (`ALLOWED_HOSTS`, `CSRF_TRUSTED_ORIGINS`, `SECURE_PROXY_SSL_HEADER`) — also tracked in L7 | 2026-11 #14 | open |
| L3-01 | high | L3 | OIDC federated credentials: subject claim pattern unspecified; 20-per-identity limit and 5-environment GitHub soft-limit risk | 2026-11 #10 | open |
| L3-02 | medium | L3 | Entra ID P2 trial lasts 30 days; free fallback must be testable before phase 2 | 2026-11 M.entra-p2 | open |
| L3-03 | medium | L3 | Branch protection + solo engineer: self-approval blocked; needs ADR | 2026-11 M.branch-protection | open |
| L3-04 | medium | L3 | `sp-claude-reader` with Cost Management Reader scoped at subscription — exposes every other resource in the personal sub | 2026-11 M.sp-claude-reader | open |
| L4-01 | blocker | L4 | Key Vault naming contradicts itself: per-build suffix vs stable `keyvault_name` in cluster secrets; also KV lifecycle (ADR) | 2026-11 #2 | open |
| L4-02 | medium | L4 | `mock_outputs_allowed_terraform_commands` includes `destroy` — can destroy with fake IDs | 2026-11 M.mock-outputs | open |
| L4-03 | medium | L4 | Phase 1 scope creep: split v0.1 → v0.1a (state + minimal CI + Claude) and v0.1b | 2026-11 M.phase-1-creep | open |
| L4-04 | low | L4 | Infracost needs API key: document free-tier and secret storage | 2026-11 M.infracost | open |
| L5-01 | medium | L5 | Nothing pinned: name the AKS module's explicit settings (K8s version, upgrade channel, WI, OIDC issuer, Azure Policy add-on); pin `azurerm ~> 4.x` to a minor | 2026-11 M.aks-version | open |
| L5-02 | medium | L5 | Spot `D2as_v5` in West Europe may be flaky; document fallback and its cost when `PLATFORM_SPOT=false` | 2026-11 M.spot | open |
| L5-03 | medium | L5 | Azure CNI powered by Cilium has no L7/FQDN policies and no Hubble | 2026-11 M.cilium | open |
| L6-01 | high | L6 | ArgoCD `argocd-k8s-auth azure` exec-provider auth to private AKS unresolved; write ADR with exact config before phase 3 | 2026-11 #11 | open |
| L6-02 | medium | L6 | Secrets layer list says Key Vault + ESO, docs use the Secrets Store CSI driver — write ADR comparing the two, do not switch yet | prompt L6 | open |
| L6-03 | high | L6 | Key Vault lifecycle: soft delete 90 days + purge protection + per-build suffix leaves soft-deleted vaults for 90 days; ADR with cheaper Demo option | prompt L6 | open |
| L6-04 | high | L6 | Registry: ACR rebuilt every session mirrors + re-signs images every time (slow, hits Docker Hub limits). Cost-aware fix: ghcr.io as persistent store, `cosign copy`/`oras cp -r` into ACR at session start. **Do not keep ACR Premium running (~€45/mo).** | 2026-11 #19, prompt L6 | open |
| L6-05 | blocker | L6 | Hub runner chicken-and-egg on first session: runner image lives in ACR which was just created; write `bootstrap.md` | 2026-11 #4 | open |
| L7-01 | blocker | L7 | Saleor + Entra ID DB auth does not work (psycopg has no first-class token refresh); ADR for password-in-Key-Vault; change 11's wording | 2026-11 #7 | open |
| L7-02 | high | L7 | AGC + Django ingress contract (see L2-03) belongs in doc 10; add dashboard login to phase 4 smoke | 2026-11 #14 | open (cross-ref L2-03) |
| L7-03 | high | L7 | Saleor migrations as PreSync hook on empty DB every session costs minutes; hook-weight + `BeforeHookCreation`; ADR for seed dataset from Blob | 2026-11 #15 | open |
| L7-04 | high | L7 | `platform-service-template` and `platform-chart` described as if they exist; mark as planned, add to 19 | 2026-11 #16 | open |
| L7-05 | medium | L7 | Static files: say how Saleor serves static files in the Demo (bake into image) | 2026-11 M.static | open |
| L7-06 | medium | L7 | Celery + Managed Redis: non-clustered policy only on Balanced/MO; prices in 14 do not reflect this | 2026-11 M.redis | open |
| L8-01 | blocker | L8 | Kyverno "signed-only from the first pod" is impossible for upstream platform images; make 11 and 08 match 20's workload-only scope and list exempt platform namespaces | 2026-11 #8 | open |
| L9-01 | high | L9 | SLO tool not named (Sloth, Pyrra, OpenSLO) and Saleor not instrumented — Demo cannot measure the SLOs it declares | 2026-11 #13 | open |
| L9-02 | high | L9 | Loki/Tempo state on a platform destroyed every night: either keep index in Blob or state openly that observability lasts one session | 2026-11 #13 | open |
| L9-03 | medium | L9 | Grafana sign-in with Entra ID through port-forward or Bastion tunnel: document redirect URI and `root_url` | 2026-11 #17 | open |
| L9-04 | low | L9 | Doc 12 vs doc 14: Grafana "no Azure Monitor data source" vs OpenCost + Azure Cost dashboards | 2026-11 L.grafana | open |
| L10-01 | high | L10 | Azure Backup for AKS restore drill, PostgreSQL PITR, weekly `pg_dump` all assume the platform exists between sessions — rewrite as a dedicated "restore test session" | 2026-11 #18 | open |
| L11-01 | medium | L11 | Add a short compliance mapping for DSGVO, ISO 27001 and BSI IT-Grundschutz (one table; no certification claim) | prompt L11 | open |
| L11-02 | high | L11 | Enterprise claims not provable: "validated, never deployed" vs "tested in Azure" — docs must say the former | 2026-11 #20 | open |
| L11-03 | low | L11 | `automated-remediation.md`: drop "fail over PostgreSQL" from approval list (Azure HA handles it) | 2026-11 L.remediation | open |
| L12-01 | blocker | L12 | **Scope vs budget ADR (most important):** write `docs/adr/NNNN-delivery-scope.md` with options A (stop after phase 4), B (1–3 built, 4+ documented with recorded demo), C (thinner phase 3 with ArgoCD on the dev cluster) | 2026-11 #1, prompt L12 | open |
| L12-02 | blocker | L12 | Hub: persistent or rebuilt per session? ADR before phase 3 | 2026-11 #9 | open |
| L12-03 | high | L12 | Cost estimate omissions: GitHub Actions minutes, Log Analytics bursts, partial-hour billing on failed destroys, Docker Hub limits, NAT data processing — add "Not priced, watch for" section | 2026-11 #12 | open |
| L12-04 | high | L12 | Strengthen the leftover-resources safeguard with an Azure-side alert (works even if GitHub Actions does not run); price it | 2026-11 #12, prompt L12 | open |
| L12-05 | medium | L12 | Kickoff prompt (20) too long: cut to ~25 lines; move CIDRs/SKUs to `_profiles/demo.hcl` | 2026-11 M.kickoff-length | open |
| L12-06 | low | L12 | Data platform (15): mark unverified claims ("€0 extra" VNet data gateway, Fabric free up to 2 TB) as not verified, or check them | 2026-11 L.data-platform | open |
| L12-07 | low | L12 | Portfolio page is a cross-repo single point of failure — vendor into `diagram/` or add a CI check | 2026-11 L.portfolio | open |
| L12-08 | medium | L12 | Add "restore test session" from L10 to the cost scenarios | 2026-11 #18 | open |

## Blueprint-related findings

Findings specific to the "Demo is a blueprint of the Enterprise design" check appear per layer as `L*-B*` and roll up here when the layer is written. The Enterprise-modules-in-the-repository decision is itself a Proposed ADR drafted during L1 work.

## L1 — Tenancy, management groups, subscriptions, landing zone, policy baseline

*Not started. See `progress.md` for the current step.*

## L2 — Networking

*Not started.*

## L3 — Identity and access

*Not started.*

## L4 — IaC and state

*Not started.*

## L5 — AKS cluster

*Not started.*

## L6 — Platform services

*Not started.*

## L7 — Workload contract and deployment control

*Not started.*

## L8 — CI/CD and supply chain security

*Not started.*

## L9 — Observability, SLOs, alerting, on-call

*Not started.*

## L10 — Backup, DR, storage

*Not started.*

## L11 — Security posture and compliance mapping

*Not started.*

## L12 — Cost, governance, data platform, roadmap

*Not started.*

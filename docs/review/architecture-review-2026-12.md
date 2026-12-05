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
| L1-01 | medium | L1 | State account policy exemption must exist before the state account; bootstrap order on a fresh tenant undocumented | 2026-11 M.state-bootstrap | fixed in docs (`bootstrap.md` + doc 04 + doc 11) |
| L1-02 | medium | L1 | Azure Policy takes 5–30 min to take effect; sessions can apply before enforcement is live | 2026-11 M.policy-propagation | fixed in docs (doc 04 + `bootstrap.md`) |
| L1-B1 | high | L1 | Enterprise components had "no folders, no modules, no profile" — breaks the blueprint claim and leaves policy rules with nothing to grip on | prompt Blueprint | **ADR 0001 — Accepted** (docs 01, 05, 20 updated; 06, 07, 19 flagged for later layers) |
| L1-B2 | medium | L1 | No Azure-Policy-level guard stopped an Enterprise resource (tagged `profile = enterprise`) from being created in the Demo subscription | prompt Blueprint | fixed in docs (new row in 04 policy table) |
| L2-01 | blocker | L2 | AKS private DNS zone owner contradicted between `03-networking.md` and `08-deployment-workflow.md` | 2026-11 #3 | fixed in docs (03 paragraph + decision-table row rewritten; 08 ordering section expanded) |
| L2-02 | medium | L2 | NAT Gateway cost trap; verify ACR/KV/storage take the private endpoint path, not NAT | 2026-11 M.nat-gateway | already handled (docs already route PE traffic off NAT; no cheaper Demo alternative — see L2 verdict) |
| L2-03 | high | L2 | AGC + Django (Saleor) public-ingress contract missing — tracked as `L7-02` because the fix lives in doc 10 (workload contract) | 2026-11 #14 | deferred to L7 |
| L2-B1 | low | L2 | Multiple Demo network shortcuts (NAT per VNet, no Firewall/Front Door/DDoS/VPN/DNS Resolver, single region) — confirm each extends without redesign | prompt Blueprint | fixed in docs (Path-to-Enterprise table in L2 section) |
| L3-01 | high | L3 | OIDC federated credentials: subject claim pattern unspecified; 20-per-identity limit and 5-environment GitHub soft-limit risk | 2026-11 #10 | fixed in docs (new table in doc 11 lists every credential; limits discussed; public-repo makes soft-limit moot) |
| L3-02 | medium | L3 | Entra ID P2 trial lasts 30 days; free fallback must be testable before phase 2 | 2026-11 M.entra-p2 | fixed in docs (doc 11 "Plan for this project": phase 1 creates permanent RG-scoped assignments and a pre-trial test proves the fallback) |
| L3-03 | medium | L3 | Branch protection: self-approval blocked for an engineer working alone on the repository; needs ADR | 2026-11 M.branch-protection | **ADR 0002 — Accepted** (04, 06, 11 edited) |
| L3-04 | medium | L3 | `sp-claude-reader` with Cost Management Reader scoped at subscription — exposes every other resource in the personal sub | 2026-11 M.sp-claude-reader | fixed in docs (doc 11 OIDC table + doc 18 scope row + doc 14 leftover-identity line all say RG-scope only) |
| L4-01 | blocker | L4 | Key Vault naming contradicts itself: per-build suffix vs stable `keyvault_name` in cluster secrets; also KV lifecycle (ADR) | 2026-11 #2 | **ADR 0003 — Accepted** (03, 05, 06, 08, 11, 13, 14, 20 edited) |
| L4-02 | medium | L4 | `mock_outputs_allowed_terraform_commands` includes `destroy` — can destroy with fake IDs | 2026-11 M.mock-outputs | fixed in docs (05) |
| L4-03 | medium | L4 | Phase 1 scope creep: split v0.1 → v0.1a (state + minimal CI + Claude) and v0.1b | 2026-11 M.phase-1-creep | fixed in docs (19) |
| L4-04 | low | L4 | Infracost needs API key: document free-tier and secret storage | 2026-11 M.infracost | fixed in docs (14) |
| L4-B1 | medium | L4 | Carry-forward from L1: doc 06 guards table (four rows per ADR 0001); `check-units.sh` must fail on a Demo list naming an Enterprise stack; `policy/profile.rego` must fail any Demo plan with `tags.profile == "enterprise"`; doc 07 must describe Enterprise module tests | L1 carry-forward | fixed in docs (06, 07) |
| L5-01 | medium | L5 | Nothing pinned: name the AKS module's explicit settings (K8s version, upgrade channel, WI, OIDC issuer, Azure Policy add-on); pin `azurerm ~> 4.x` to a minor | 2026-11 M.aks-version | fixed in docs (04 + 05 + 20) |
| L5-02 | medium | L5 | Spot `D2as_v5` in West Europe may be flaky; document fallback and its cost when `PLATFORM_SPOT=false` | 2026-11 M.spot | fixed in docs (06 + 14) |
| L5-03 | medium | L5 | Azure CNI powered by Cilium has no L7/FQDN policies and no Hubble | 2026-11 M.cilium | fixed in docs (01 + 11) |
| L6-01 | high | L6 | ArgoCD `argocd-k8s-auth azure` exec-provider auth to private AKS unresolved; write ADR with exact config before phase 3 | 2026-11 #11 | **ADR 0004 — Accepted** (doc 08 updated) |
| L6-02 | medium | L6 | Secrets layer list says Key Vault + ESO, docs use the Secrets Store CSI driver — write ADR comparing the two, do not switch yet | prompt L6 | **ADR 0005 — Accepted** (doc 11 updated) |
| L6-03 | high | L6 | Key Vault lifecycle: soft delete 90 days + purge protection + per-build suffix leaves soft-deleted vaults for 90 days; ADR with cheaper Demo option | prompt L6 | already resolved by ADR 0003 in L4 |
| L6-04 | high | L6 | Registry: ACR rebuilt every session mirrors + re-signs images every time (slow, hits Docker Hub limits). Cost-aware fix: ghcr.io as persistent store, `cosign copy`/`oras cp -r` into ACR at session start. **Do not keep ACR Premium running (~€45/mo).** | 2026-11 #19, prompt L6 | **ADR 0006 — Accepted** (docs 08, 11, 14 updated) |
| L6-05 | blocker | L6 | Hub runner chicken-and-egg on first session: runner image lives in ACR which was just created; write `bootstrap.md` | 2026-11 #4 | fixed in docs (08 runner image source) |
| L7-01 | blocker | L7 | Saleor + Entra ID DB auth does not work (psycopg has no first-class token refresh); ADR for password-in-Key-Vault; change 11's wording | 2026-11 #7 | **ADR 0007 — Accepted** (doc 11 updated) |
| L7-02 | high | L7 | AGC + Django ingress contract (see L2-03) belongs in doc 10; add dashboard login to phase 4 smoke | 2026-11 #14 | fixed in docs (10 Django section + phase-4 smoke test) |
| L7-03 | high | L7 | Saleor migrations as PreSync hook on empty DB every session costs minutes; hook-weight + `BeforeHookCreation`; ADR for seed dataset from Blob | 2026-11 #15 | **ADR 0008 — Accepted** (doc 10 updated) |
| L7-04 | high | L7 | `platform-service-template` and `platform-chart` described as if they exist; mark as planned, add to 19 | 2026-11 #16 | fixed in docs (21 status note + 19 phase-4 row) |
| L7-05 | medium | L7 | Static files: say how Saleor serves static files in the Demo (bake into image) | 2026-11 M.static | fixed in docs (10) |
| L7-06 | medium | L7 | Celery + Managed Redis: non-clustered policy only on Balanced/MO; prices in 14 do not reflect this | 2026-11 M.redis | fixed in docs (10 + 14 lines and totals) |
| L8-01 | blocker | L8 | Kyverno "signed-only from the first pod" is impossible for upstream platform images; make 11 and 08 match 20's workload-only scope and list exempt platform namespaces | 2026-11 #8 | fixed in docs (08 new scope subsection + 11 admission/supply-chain rows) |
| L9-01 | high | L9 | SLO tool not named (Sloth, Pyrra, OpenSLO) and Saleor not instrumented — Demo cannot measure the SLOs it declares | 2026-11 #13 | **ADR 0009 — Accepted** (docs 12 + 21 updated) |
| L9-02 | high | L9 | Loki/Tempo state on a platform destroyed every night: either keep index in Blob or state openly that observability lasts one session | 2026-11 #13 | fixed in docs (12 — between-session-state table) |
| L9-03 | medium | L9 | Grafana sign-in with Entra ID through port-forward or Bastion tunnel: document redirect URI and `root_url` | 2026-11 #17 | fixed in docs (12 — redirect URI + root_url + external secret) |
| L9-04 | low | L9 | Doc 12 vs doc 14: Grafana "no Azure Monitor data source" vs OpenCost + Azure Cost dashboards | 2026-11 L.grafana | fixed in docs (14 — Dashboards row disambiguated) |
| L10-01 | high | L10 | Azure Backup for AKS restore drill, PostgreSQL PITR, weekly `pg_dump` all assume the platform exists between sessions — rewrite as a dedicated "restore test session" | 2026-11 #18 | fixed in docs (13 — new "The restore test session" subsection + Proving recovery + Demo build + Phases + Rules) |
| L11-01 | medium | L11 | Add a short compliance mapping for DSGVO, ISO 27001 and BSI IT-Grundschutz (one table; no certification claim) | prompt L11 | fixed in docs (11 — new "Compliance mapping" section) |
| L11-02 | high | L11 | Enterprise claims not provable: "validated, never deployed" vs "tested in Azure" — docs must say the former | 2026-11 #20 | fixed in docs (11 — new "Enterprise claims and their proof" section + 04 mg-prod rules paragraph) |
| L11-03 | low | L11 | `automated-remediation.md`: drop "fail over PostgreSQL" from approval list (Azure HA handles it) | 2026-11 L.remediation | fixed in docs (16 approval row + triage step 5) |
| L12-01 | blocker | L12 | **Scope vs budget ADR (most important):** write `docs/adr/NNNN-delivery-scope.md` with options A (stop after phase 4), B (1–3 built, 4+ documented with recorded demo), C (thinner phase 3 with ArgoCD on the dev cluster) | 2026-11 #1, prompt L12 | **Proposed ADR 0010** — recommended Option A, waiting on engineer decision |
| L12-02 | blocker | L12 | Hub: persistent or rebuilt per session? ADR before phase 3 | 2026-11 #9 | **ADR 0011 — Accepted** (rebuilt per session) |
| L12-03 | high | L12 | Cost estimate omissions: GitHub Actions minutes, Log Analytics bursts, partial-hour billing on failed destroys, Docker Hub limits, NAT data processing — add "Not priced, watch for" section | 2026-11 #12 | fixed in docs (14 — new "Not priced, watch for" section) |
| L12-04 | high | L12 | Strengthen the leftover-resources safeguard with an Azure-side alert (works even if GitHub Actions does not run); price it | 2026-11 #12, prompt L12 | fixed in docs (14 — Azure Monitor log alert ~€1.50/mo) |
| L12-05 | medium | L12 | Kickoff prompt (20) too long: cut to ~25 lines; move CIDRs/SKUs to `_profiles/demo.hcl` | 2026-11 M.kickoff-length | fixed in docs (20 — 97 → 25 lines) |
| L12-06 | low | L12 | Data platform (15): mark unverified claims ("€0 extra" VNet data gateway, Fabric free up to 2 TB) as not verified, or check them | 2026-11 L.data-platform | fixed in docs (15 — "Not verified" notes with Learn URLs) |
| L12-07 | low | L12 | Portfolio page is a cross-repo single point of failure — vendor into `diagram/` or add a CI check | 2026-11 L.portfolio | fixed in docs (README — portfolio-link-check workflow named) |
| L12-08 | medium | L12 | Add "restore test session" from L10 to the cost scenarios | 2026-11 #18 | fixed in docs (14 Scenarios table; new total €240–475) |

## Blueprint-related findings

Findings specific to the "Demo is a blueprint of the Enterprise design" check appear per layer as `L*-B*` and roll up here when the layer is written. The Enterprise-modules-in-the-repository decision is itself a Proposed ADR drafted during L1 work.

## L1 — Tenancy, management groups, subscriptions, landing zone, policy baseline

Docs read: [`01`](../architecture/01-overview.md), [`02`](../architecture/02-subscription-model.md), [`04`](../architecture/04-governance-enterprise-layer.md), [`05`](../architecture/05-iac-terragrunt.md), [`11`](../architecture/11-security.md), [`13`](../architecture/13-storage-backup-dr.md) (region + state), [`20`](../architecture/20-kickoff-prompt.md).

Session trace: the first-ever session on a fresh tenant goes `az login` → `terraform/bootstrap/` → migrate bootstrap state → `_global/foundation` → `_global/monitoring` → `_global/governance`. Normal sessions after phase 2 skip all of this; `_global/*` carries `prevent_destroy` and survives every teardown.

### Findings

**L1-01 — State-account bootstrap order on a fresh tenant** (medium)

Agree with the 2026-11 review. The bootstrap had no written order and the "deny public network access" rule in [`04-governance-enterprise-layer.md`](../architecture/04-governance-enterprise-layer.md) looked circular ("state account breaks the rule → needs an exemption → but the exemption is in phase 2 governance, which needs state"). On a fresh tenant the circle resolves naturally — the state account is created before the rule exists, so the first apply has nothing to be denied by — but the order was nowhere written. A later recovery that recreates the state account under an active policy has to create the exemption first.

- **Fix:** new file [`docs/architecture/bootstrap.md`](../architecture/bootstrap.md) covering the fresh-tenant order (B1–B9), the state-account exemption's atomic creation with its rule in B8, and the recovery scenario; added to the README index as "on a fresh tenant only"; doc 04 and doc 11 updated to point at it.
- **Cost:** €0. Docs only.

**L1-02 — Azure Policy propagation delay** (medium)

Agree. Policy takes 5–30 minutes after an assignment to start evaluating; during that window a plan looks compliant because nothing denies. Because `_global/governance` lives in the persistent layer, normal sessions never hit the window, but phase 2 (first apply) and any later edit to `_global/governance` do.

- **Fix:** doc 04 now carries a *Policy propagation delay* section; `scripts/smoke/wait-for-policy.sh` is named as the phase 2 release gate (creates a non-compliant resource in `rg-ci-test`, polls for the Deny or an Activity Log `PolicyEvaluationDetails` event, 30-minute timeout). The script itself is written in phase 2 (no code this session); the design is docs-only here.
- **Cost:** €0 for the design. The script runs in a persistent `rg-ci-test` and creates a storage account for seconds; amortised cost is below €0.01 per run.

**L1-B1 — Enterprise modules and profile missing** (high, blueprint)

Not in the 2026-11 review. Found while applying the Blueprint check: doc 20 said "Enterprise components are never deployed: **no stack folders, no modules, no profile** for them", doc 05 said "Enterprise components have no folders", and doc 05's `root.hcl` comment said `enterprise.hcl` was "described but not created". That contradicts the Demo-is-a-blueprint claim added to doc 01 in Step 0: a Demo-to-Enterprise step without pre-existing modules is a rewrite, not an extension, and the Enterprise-targeting policy rules in doc 04 had no code to apply to.

- **Fix:** [ADR 0001](../adr/0001-enterprise-modules-in-repo.md), **Accepted** per the engineer's decision 2026-12-03. Every Enterprise component gets a Terraform module and a stack folder in the tree, plus `_profiles/enterprise.hcl`. The modules ship with `tests/` using `mock_provider "azurerm"`, so they are validated by CI at €0 but never applied. Docs 01, 05 and 20 updated in this commit; docs 06 (guards table), 07 (how the Enterprise modules are tested), 19 (where the module and stack writing fits in the delivery plan) are flagged in the findings index for L4, L4 and L12 respectively.
- **Cost:** €0 in Azure. CI runs on a public repo so GitHub Actions minutes are free. Module authoring time is not in this session.
- **Path to Enterprise rating:** extension-only. The seam list in ADR 0001 is covered fully by the current module interfaces (`outbound_type`, `firewall_private_ip`, `zones`, `ddos_protection_plan_id`, redundancy inputs). Two seams require a rebuild from code rather than an in-place migration (AKS zones and `outboundType`, PostgreSQL zone-redundant HA); for this platform that is fine because clusters and servers are routinely rebuilt from code. Flagged in the ADR.

**L1-B2 — No subscription-level Deny on `profile = enterprise`** (medium, blueprint)

Not in the 2026-11 review. Found while listing the four guards in ADR 0001. Guards 1–3 (`demo.hcl`, `check-units.sh`, Conftest) all live in the repository and can be bypassed by editing the repository. Guard 4 — an Azure Policy with effect **Deny** on the Demo subscription for tag `profile = enterprise` — is the last line of defence, and only it works if every repository check is bypassed.

- **Fix:** new row in doc 04's policy table at "This subscription (Demo)" scope; interaction with the mg-prod rules documented in ADR 0001; removal path for an Enterprise customer documented in both.
- **Cost:** €0. Policy assignments cost nothing.

### Verdicts on the 2026-11 review points attributed to L1

| 2026-11 point | Verdict | Where resolved |
| --- | --- | --- |
| State bootstrap chicken-and-egg (`M.state-bootstrap`) | Agree | `L1-01` above |
| Policy propagation delay 5–30 min (`M.policy-propagation`) | Agree | `L1-02` above |

### Path to Enterprise (per Demo shortcut in this layer)

| Demo shortcut | Enterprise counterpart | Change required | Rating |
| --- | --- | --- | --- |
| One subscription under `mg-landingzones` | Five subscriptions (hub, dev, qa, prod, data) under their management groups | Edit five `env.hcl` files to carry the right `subscription_id`; flip the `policy_scope` variable in `_global/governance` from "resource-group scope" to "management-group scope"; unassign guard 4 on the non-prod subscriptions and move it to a tag-based scope that only covers nonprod subs | extension only |
| Prod-grade rules assigned at resource-group scope | Assigned at mg-prod | Same `policy_scope` variable flip | extension only |
| Policy rules target `profile = enterprise` but never match (no enterprise resources exist) | Rules match real resources tagged `profile = enterprise` | Switch the profile to `enterprise.hcl`; guard 4 is unassigned on the prod subscription so the Enterprise resources can be created | extension only |
| No access to an Entra ID P2 tenant between the trial expiring and the Enterprise rollout | Permanent P2 licences for the admin accounts, PIM and Conditional Access always on | Buy licences; convert resource-group-scoped permanent role assignments back to PIM-eligible at the management-group scope | extension only (ADR already recorded in doc 11) |

No redesign is required to reach the Enterprise layout from this layer.

### Definition of done

- [x] Docs 01, 02, 04, 05, 11, 13 (region + state), 20 read.
- [x] Every 2026-11 L1 point has a verdict.
- [x] All blocker / high findings resolved: `L1-B1` by ADR 0001 (Accepted), `L1-01`/`L1-02`/`L1-B2` by direct doc edits.
- [x] Contradictions removed between docs: the Enterprise-modules-exist-in-repo stance is now stated once in ADR 0001 and each of 01, 05, 20 links to it; `bootstrap.md` is the single home for the first-time order.
- [x] Every euro figure added has a source and date: no new costs introduced in this layer.
- [x] "Path to Enterprise" check done, all rated **extension only**.
- [x] Findings index and `progress.md` updated.

## L2 — Networking

Docs read: [`03-networking.md`](../architecture/03-networking.md) (whole file), [`08-deployment-workflow.md`](../architecture/08-deployment-workflow.md) ("Private API names across VNets" and "Where each job runs"), [`14-cost-estimate.md`](../architecture/14-cost-estimate.md) (NAT and private-endpoint lines), [`20-kickoff-prompt.md`](../architecture/20-kickoff-prompt.md) (phase 3 subnet / DNS zone wording).

Session trace: a normal session needs working DNS resolution from the hub to each spoke's private API before `03-mgmt-cluster` can bring ArgoCD up and talk to the dev cluster. If the AKS private DNS zone is per-cluster, as doc 03 implied, the hub cannot resolve dev's API name until an extra `azurerm_private_dns_zone_virtual_network_link` is added after the cluster exists — which introduces an apply-order cycle. Doc 08 already carried the correct design (hub-owned zone, linked to every VNet, cluster passes the zone's ID at creation); doc 03 simply contradicted it.

### Findings

**L2-01 — AKS private DNS zone ownership** (blocker)

Agree with the 2026-11 review. The hub-owned-zone pattern in doc 08 is the right design: one zone in `hub/01-network`, linked to every VNet, with each cluster created with `private_dns_zone_id` pointing at it. Any session that currently followed doc 03 would hit a cross-VNet resolution gap: ArgoCD and the hub runner live in the hub VNet, but the cluster-managed zone links only to the cluster's own VNet by default.

- **Fix:** doc 03's "Who creates the AKS zone" paragraph rewritten to match doc 08; the "AKS private API DNS" row in doc 03's decision table rewritten (hub-owned is **Chosen**, cluster-managed is **Rejected** with the reason). Doc 08's "Private API names across VNets" section expanded with the full ordering requirement (zone exists → zone is linked to the cluster's VNet → cluster's user-assigned identity holds Private DNS Zone Contributor on the zone and Network Contributor on its subnet → `az aks create`). Stale-A-record cleanup noted in the teardown paragraph.
- **Cost:** €0. Design was already correct in 08; 03 was the drifted doc.

**L2-02 — NAT Gateway cost trap** (medium — closed)

Agree with the symptom (one NAT per VNet is a committed hourly cost), disagree with the proposed alternative. Checking each path:

- **ACR, Key Vault, PostgreSQL, Blob:** reached through private endpoints inside each VNet. Private-endpoint traffic stays on the Azure backbone and does not traverse the NAT Gateway at all. Doc 03 line 128 already states this ("the private endpoint subnets do not attach to NAT; private endpoints have no outbound traffic"). No change needed.
- **AGC delegated subnets:** not attached to NAT — AGC manages its own outbound (same doc 03 line). No change.
- **Only AKS node pools and the hub runner subnet use NAT.** This is the Azure control-plane traffic, the kubelet, the image mirror pull (one-off per session), and image pulls from ACR (which for private endpoints stay on the backbone anyway; only the first metadata lookup on login goes outbound).
- **A single hub NAT with routing is not viable.** Azure NAT Gateway serves only subnets in its own VNet; it has no concept of accepting traffic from a peered VNet. A single egress point for all spokes would require an Azure Firewall or an NVA in the hub, which is the Enterprise design (€0.76+/hour, >5× more than three NATs per hour at €0.13 total).

The 2026-11 review suggested "a single hub NAT shared via UDR" — that is physically not possible with Azure NAT Gateway. No ADR; no doc change. **Verdict:** NAT per VNet stays; the design is already as cheap as the Demo can get without moving to Firewall (Enterprise). The three-NAT cost (€0.13/hour total) is the correct line in doc 14.

**L2-03 — AGC + Django ingress contract missing** (high — deferred to L7)

Agree. The AGC resource (ingress) is created by Terraform (doc 03) but the Django-side settings that Saleor needs behind AGC (`ALLOWED_HOSTS`, `CSRF_TRUSTED_ORIGINS`, `SECURE_PROXY_SSL_HEADER`, trusted-proxy IPs) are nowhere in the docs; the dashboard login would 403 on CSRF. The fix touches doc 10 (workload contract) and the phase 4 smoke test, not the networking layer itself.

- **Fix:** tracked as `L7-02`; resolved when L7 is written.

**L2-B1 — Path to Enterprise for each network shortcut** (low, blueprint)

Not in the 2026-11 review. Found while applying the Blueprint check. Each Demo network shortcut has an Enterprise counterpart; the question is whether any requires a redesign.

| Demo shortcut | Enterprise counterpart | Seam already in the Demo | Change required | Rating |
| --- | --- | --- | --- | --- |
| NAT Gateway per VNet (hub, dev, prod) | Azure Firewall at the hub with UDR forcing spoke egress through it | `network` module takes `outbound_type` and `firewall_private_ip`; every spoke node subnet has a route table ready for a `0.0.0.0/0` next-hop; AKS `outbound_type` is a module input | Add `hub/firewall` stack (module per ADR 0001); flip `outbound_type = "userDefinedRouting"` in each spoke's profile value; rebuild AKS clusters (outboundType is fixed at cluster creation) | extension + cluster rebuild (fine for this platform — see ADR 0001) |
| No DDoS Network Protection | DDoS Network Protection plan on the hub VNet | `network` module takes `ddos_protection_plan_id` (null in Demo); hub VNet module accepts it | Create `hub/ddos` stack and pass its plan ID into every VNet through Terragrunt dependencies | extension only |
| AGC public, no Front Door | Front Door Premium → AGC via Private Link Service; AGC's public IP NSG-restricted to `AzureFrontDoor.Backend` service tag | AGC module exposes its internal LB ID as an output; spoke `network` module carries `front_door_only` flag that switches the AGC NSG rule from `Internet` to `AzureFrontDoor.Backend` | Add `prod/frontdoor` stack; flip `front_door_only = true` in prod profile | extension only |
| No VPN Gateway | Site-to-site VPN Gateway in the hub | Hub VNet reserves `GatewaySubnet`; spoke peering carries `use_remote_gateways` behind a flag (false in Demo) | Add `hub/vpn` stack; flip the spoke flag through the profile | extension only |
| No DNS Private Resolver | DNS Private Resolver inbound + outbound endpoints in the hub | Hub VNet reserves `snet-resolver-inbound` and `snet-resolver-outbound` with subnet delegations | Add `hub/dns-resolver` stack | extension only |
| Hub-owned AKS private DNS zone, linked to Demo VNets only | Same zone, additionally linked to `vnet-qa` and `vnet-data` | Zone is created with a `for_each` over a list of VNet IDs passed in by the profile | Enterprise profile adds the extra VNet IDs to the list | extension only |
| Single region | Paired-region DR: `hub-dr` and `prod-dr` in North Europe (see [`13-storage-backup-dr.md`](../architecture/13-storage-backup-dr.md)) | Address plan reserves `10.1.0.0/14` for the DR region; DR folders exist in the tree per ADR 0001 | Enterprise `dr` profile lists `hub-dr/*` and `prod-dr/*`; apply under the gated workflow | extension only |
| CIDR `10.0.0.0/14` primary, `10.1.0.0/14` DR | Same | — | — | already Enterprise-ready |

**No Demo network choice requires redesign to reach Enterprise.** The two shortcuts that need a rebuild from code rather than in-place migration are AKS `outbound_type` (same cluster-rebuild seam as the L1 zone-redundancy case) and nothing else at this layer.

### Verdicts on the 2026-11 review points attributed to L2

| 2026-11 point | Verdict | Where resolved |
| --- | --- | --- |
| AKS private DNS zone — who owns it? (#3) | Agree — doc 03 was the drifted file; doc 08 was already right | `L2-01` above |
| NAT Gateway cost trap (`M.nat-gateway`) | Disagree with the "single hub NAT" fix (not possible with Azure NAT Gateway); agree the cost should be understood. No action; doc 14 already lists it accurately | `L2-02` above |
| AGC + Django ingress contract missing (#14) | Agree; tracked under L7 because the fix belongs in doc 10 | `L2-03` / `L7-02` |

### Definition of done

- [x] Docs 03 (full), 08 (DNS section + bootstrap order), 14 (NAT lines) read.
- [x] Every 2026-11 L2 point has a verdict.
- [x] All blocker / high findings resolved: `L2-01` fixed in docs; `L2-03` deferred to L7 where the fix belongs.
- [x] No contradiction left about the AKS private DNS zone: the single source of truth is doc 08, and doc 03 points at it.
- [x] No new euro figures added; doc 14's NAT lines were cross-checked against the per-VNet design.
- [x] Path to Enterprise rated for every Demo network shortcut; all **extension only** (one requires a cluster rebuild — explicitly fine for this platform per ADR 0001).
- [x] Findings index and `progress.md` updated.

## L3 — Identity and access

Docs read: [`02-subscription-model.md`](../architecture/02-subscription-model.md), [`04-governance-enterprise-layer.md`](../architecture/04-governance-enterprise-layer.md) (GitHub Actions + management-group rows), [`08-deployment-workflow.md`](../architecture/08-deployment-workflow.md) ("Where each job runs" and workload-identity paragraphs), [`11-security.md`](../architecture/11-security.md) (whole file, especially Licences and Gaps closed), [`18-claude-code-setup.md`](../architecture/18-claude-code-setup.md) (MCP table and permissions), [`20-kickoff-prompt.md`](../architecture/20-kickoff-prompt.md) (persistent-layer and access rules).

Session trace: a normal session needs the engineer signed in (direct, with P2 → PIM activation; fallback, with permanent RG-scoped roles) and CI running with OIDC-issued tokens on every workflow that touches Azure. Before phase 2 there is no PIM; before phase 3 the Free account's vCPU quotas bite. The weakest moment is the day the P2 trial ends, where a project with no tested fallback is one portal setting away from being locked out of its own prod subscription.

### Findings

**L3-01 — OIDC federated credential inventory** (high)

Agree. Doc 11 stated the pattern (`repo:<owner>/<repo>:environment:<env>`) but did not list the actual credentials, which identities they belong to or what Azure role each gets. Without the list, two things were unknowable from the docs:

1. Whether the design respects Microsoft's **20-federated-credentials-per-user-assigned-identity** limit at any environment-count.
2. Whether every subject's workflow declares the matching `environment:` block, which GitHub requires or the token exchange fails with `AADSTS700016`.

- **Fix:** new table in [`11-security.md`](../architecture/11-security.md) *GitHub OIDC federated credentials* listing seven identities: `mi-ci-hub`, `mi-ci-dev`, `mi-ci-prod`, `mi-ci-integration`, `mi-ci-release`, `mi-ci-leftover`, and `sp-claude-reader` (certificate auth, no OIDC subject). Each credential's subject, Azure role and scope spelled out. A *Limits and non-concerns* paragraph records: at most three subjects per CI identity (plan/apply/destroy), five at Enterprise (adding qa/data), well under 20; GitHub's private-repo environment soft-limit does not apply to a public repo; the `concurrency:` group naming convention makes a missing `environment:` block fail loudly.
- **Cost:** €0. All identities are already in `_global/foundation` scope.

**L3-02 — Entra ID P2 fallback must be testable before phase 2** (medium)

Agree. Doc 11 already described the fallback — convert PIM-eligible to permanent RG-scoped assignments — but did not say *when or how it is verified*. One P2 trial per tenant means there is no "try the fallback, then roll back" option; testing must happen before the trial starts.

- **Fix:** [`11-security.md`](../architecture/11-security.md) *Plan for this project* now specifies: phase 1 creates **permanent** RG-scoped Owner assignments for the engineer and permanent-root Global Administrator for the two break-glass accounts; end of phase 1 runs a pre-trial fallback test (disposable `terragrunt apply` in `rg-ci-test` using the engineer's direct sign-in, no PIM) and records the result in `docs/dr/results.md` as "Entra P2 fallback verified on \<date\>". Phase 2 then starts the trial with PIM-eligible assignments *on top of* the permanent ones, so the eligible set is a strict superset. When the trial ends, removing the PIM-eligible layer leaves the already-tested fallback.
- **Cost:** €0. The test apply creates a storage account for seconds inside `rg-ci-test`.

**L3-03 — Prod approval gate for an engineer** (medium)

Agree. GitHub strictly prevents the user who triggers a deployment from approving their own run. The design calls for required reviewers on the prod environment, so an engineer who is the only person on the repository cannot pass the gate without another identity.

- **Fix:** [ADR 0002 — Prod approval gate for an engineer](../adr/0002-prod-approval-gate.md), **Accepted**: no approval gate on the prod environment; the PR review on `main` is the one real checkpoint, `block-prod.sh` and OIDC environment scoping cover accidental runs. The ADR carries an explicit note that required reviewers come back on at the first team member — a repository-settings change plus a CODEOWNERS edit, no Terraform change. Docs 04, 06 and 11 are updated to say so.
- **Cost:** €0.

**L3-04 — `sp-claude-reader` scope** (medium)

Agree. Doc 18 said Claude's identity had "Reader on the platform resource groups and Cost Management Reader" without specifying the scope of Cost Management Reader. The default assumption — subscription scope — would let `az consumption usage list` enumerate every resource in the engineer's personal subscription, which breaks the "read-only, minimal blast radius" posture.

- **Fix:** [`11-security.md`](../architecture/11-security.md) OIDC table makes it explicit: Reader *and* Cost Management Reader are both at individual resource-group scope (`rg-hub-*`, `rg-dev-*`, `rg-prod-*`, `_global/*`); never at subscription scope. The same scope wording is added to [`18-claude-code-setup.md`](../architecture/18-claude-code-setup.md) and the Cost Management note in [`14-cost-estimate.md`](../architecture/14-cost-estimate.md) now names `mi-ci-leftover` with the same RG-scope restriction.
- **Cost:** €0. Cost Management API supports per-RG queries, so no functionality is lost.

### Verdicts on the 2026-11 review points attributed to L3

| 2026-11 point | Verdict | Where resolved |
| --- | --- | --- |
| OIDC federated credentials (#10) | Agree; the subject pattern, 20-cred limit and (non-applicable) 5-env limit all resolved in docs | `L3-01` |
| Entra ID P2 trial fallback (`M.entra-p2`) | Agree; testable-before-trial added to the plan | `L3-02` |
| Branch protection, engineer working alone on the repository (`M.branch-protection`) | Agree; needs an ADR | `L3-03` → ADR 0002 **Accepted** |
| `sp-claude-reader` scope (`M.sp-claude-reader`) | Agree; narrowed to RG scope | `L3-04` |

### Path to Enterprise (per Demo shortcut in this layer)

| Demo shortcut | Enterprise counterpart | Change required | Rating |
| --- | --- | --- | --- |
| One OIDC identity per environment with RG-scoped roles | One identity per environment with MG-scoped roles under the proper subscription | Flip role-assignment scope from RG to MG; the role-assignment resource takes the scope as a variable | extension only |
| Engineer's permanent Owner on RGs (fallback and daily use after trial) | PIM-eligible roles at MG scope with approval and time limits | Permanent assignments stay as a last-resort fallback; PIM eligibility is added on top at MG scope | extension only |
| No required reviewers on the prod environment ([ADR 0002](../adr/0002-prod-approval-gate.md) — one engineer owns the platform end to end) | Required reviewers are a GitHub team of engineers; `require review from code owners` on `terraform/live/prod/**` | Repository-settings change (flip required-reviewers on, add the team) plus a CODEOWNERS edit; no Terraform change | extension only |
| `sp-claude-reader` with RG-scoped Reader + Cost Management Reader | Same identity with the same scope moved to each environment's subscription | The role-assignment scope is already a variable; the identity is created per environment in `_global/foundation` | extension only |
| Permanent break-glass Global Administrator at tenant root | Same, with hardware MFA and a strict break-glass runbook | Policy and process change only | extension only |
| Entra ID P2 trial (30 days) → free tier fallback | Permanent P2 licences for admin and approver accounts | Buy licences; no code change | extension only |

No redesign required. All identity extensions are variable flips or scope changes.

### Definition of done

- [x] Docs 02, 04, 08, 11, 14 (leftover row), 18, 20 (phase-1 identities line) read.
- [x] Every 2026-11 L3 point has a verdict.
- [x] All blocker / high findings resolved: `L3-01` fixed in docs; `L3-02`/`L3-04` fixed in docs; `L3-03` decided by ADR 0002 (Accepted) with docs 04, 06, 11 updated.
- [x] One place per fact: OIDC credential list lives in doc 11, referenced from docs 04 and 18. Fallback plan lives in doc 11 §"Plan for this project".
- [x] No new euro figures — all L3 changes are €0.
- [x] Path-to-Enterprise rated for every L3 Demo shortcut; all **extension only**.
- [x] Findings index and `progress.md` updated.

## L4 — IaC and state

Docs read: [`05-iac-terragrunt.md`](../architecture/05-iac-terragrunt.md) (whole file), [`06-deployment-control.md`](../architecture/06-deployment-control.md) (whole file), [`07-testing.md`](../architecture/07-testing.md) (whole file; especially the module-tests and plan-policy-tests sections), [`08-deployment-workflow.md`](../architecture/08-deployment-workflow.md) (KV annotation line 75), [`11-security.md`](../architecture/11-security.md) (threat table row on Data), [`13-storage-backup-dr.md`](../architecture/13-storage-backup-dr.md) (Key Vault and Backup vault sections), [`14-cost-estimate.md`](../architecture/14-cost-estimate.md) (teardown note, FinOps row), [`19-portfolio-delivery-plan.md`](../architecture/19-portfolio-delivery-plan.md) (phase table), [`20-kickoff-prompt.md`](../architecture/20-kickoff-prompt.md) (teardown one-liner), [ADR 0001](../adr/0001-enterprise-modules-in-repo.md) (guards table).

Session trace: on every session the hub runner authenticates with its environment OIDC identity, Terragrunt reads `root.hcl` and generates the backend + provider, the `enabled` value for each stack comes from `demo.hcl`, and `terragrunt run --all apply` traverses the dependency graph. The weakest part of the current L4 design is the Key Vault lifecycle: the per-build suffix pattern (docs 06 and 13) and the stable `keyvault_name` annotation (doc 08) cannot both be true, and purge protection on every vault (doc 11) accumulates soft-deleted vaults until the 250-per-region soft limit is reached.

### Findings

**L4-01 — Key Vault naming and lifecycle** (blocker)

Agree with the 2026-11 review. Doc 06 and doc 13 said the Demo vault name "carries a per-build suffix", doc 08 wrote a stable `keyvault_name` annotation into the ArgoCD cluster secret, and doc 11 listed "Key Vault with purge protection" as a data control. The three statements cannot coexist: a session-changing vault name forces every ApplicationSet to re-sync on every session with a race window where ArgoCD can read a stale annotation; and purge protection with Demo's destroy-nightly cadence accumulates soft-deleted vaults at the 250-per-region limit.

- **Fix:** [ADR 0003 — Key Vault in the persistent layer](../adr/0003-persistent-key-vault.md), **Accepted** 2026-12-04. Key Vault lives in `_global/foundation`, is never destroyed between sessions, and runs with 90-day soft delete and purge protection on in both Demo and Enterprise — Demo gets the Enterprise lifecycle, matching the blueprint claim. The `keyvault_name` cluster-secret annotation is stable by construction. Network split: the vault resources and the `privatelink.vaultcore.azure.net` DNS zone are persistent; each environment's PE and VNet link are session-scoped (in `hub/02-shared`, `dev/network`, `prod/network`). One YAML inventory (`scripts/bootstrap/secrets.yaml`), one script (`seed-vault.sh`, phase 3 onwards, from the hub runner) — generates random values create-if-missing for platform-generated entries and skips `external: true` entries (Grafana OIDC, ArgoCD GitHub auth; engineer sets by hand). Rotation is by new version, never by delete. Terraform reads via `data "azurerm_key_vault_secret"`, never writes. Downstream docs 03 (DNS-zone table), 05 (`_global/foundation` row, `02-shared` comment, dev spoke dependency line), 06 (teardown bullet), 08 (hub-foundation step), 11 (threat-table row + new Secrets catalogue subsection), 13 (Key Vault section rewritten), 14 (teardown note + persistent-layer line), 20 (teardown one-liner) all updated in this commit.
- **Cost:** €0. `az keyvault purge` is a single API call. No new identities needed — the environment's CI identity already holds Contributor at the resource-group scope.
- **Waiting on:** engineer's decision on ADR 0003.

**L4-02 — Mock outputs and destroy** (medium)

Agree with the 2026-11 review. [`05-iac-terragrunt.md`](../architecture/05-iac-terragrunt.md) had `mock_outputs_allowed_terraform_commands = ["validate", "plan", "destroy"]`. The `destroy` entry is the risky one: a Terragrunt destroy with mocked dependency outputs can proceed with fake IDs where a real destroy should have errored, and it hides broken dependency state from the engineer.

The common objection — that fresh `run --all destroy` on a never-applied repo needs mocks to resolve the dependency graph — is not real in this design. `run --all destroy` runs in reverse-dependency order, so upstream outputs are always present when a downstream stack destroys. A fresh never-applied repo has empty state in every stack, and Terragrunt errors with "unable to read outputs" — which is the correct answer: the engineer should apply upstream first (or do nothing, since there is nothing to destroy).

- **Fix:** [`05-iac-terragrunt.md`](../architecture/05-iac-terragrunt.md) now reads `mock_outputs_allowed_terraform_commands = ["validate", "plan"]`, with a comment explaining why destroy is excluded.
- **Cost:** €0.

**L4-03 — Phase 1 scope creep** (medium)

Agree. The original phase 1 in [`19-portfolio-delivery-plan.md`](../architecture/19-portfolio-delivery-plan.md) carried seven deliverables — the state backend, the persistent layer, GitHub hardening, the Azure DevOps project, CI from day one, the Claude Code setup, and the first module frozen as the canonical pattern. On a one-engineer budget that is two phases, not one. If the state backend takes a week to get right (bootstrap order, policy exemption, Entra-only auth, the `prevent_destroy` guard), there is no `_global/foundation` to show at phase end, and the "every phase deployed end to end" rule fails.

- **Fix:** [`19-portfolio-delivery-plan.md`](../architecture/19-portfolio-delivery-plan.md) now splits phase 1 into **v0.1a (Repo and state)** — `CLAUDE.md`, `.claude/`, minimal CI, state backend with its policy exemption — and **v0.1b (Foundation)** — the persistent layer, GitHub hardening, the Azure DevOps project, the first-module freeze, and the Entra P2 fallback test from L3-02. The phase-2 row names the two new policy assignments introduced by L1-B2 (guard 4 on `profile = enterprise`) and ADR 0003 (Enterprise-only purge protection), and the carry-forward list drops two items that are now owned by phase 2 and phase 3.
- **Cost:** €0. Splitting a phase changes the release cadence, not the resource count.

**L4-04 — Infracost API key** (low)

Agree. [`14-cost-estimate.md`](../architecture/14-cost-estimate.md) listed Infracost under FinOps visibility but did not say the CLI needs an API key. The free Infracost Cloud tier covers the Demo cadence (verified at 2026-12-03; needs re-check before each release).

- **Fix:** doc 14 now says the `INFRACOST_API_KEY` is a free Infracost Cloud key, stored as a GitHub Actions secret, scoped to the `infracost` workflow, and not committed.
- **Cost:** €0. Free-tier Infracost plus GitHub Actions secrets are free.

**L4-B1 — Carry-forward from L1** (medium, blueprint)

Not in the 2026-11 review. ADR 0001 flagged three L4 and L4-adjacent items to pick up in this layer, plus a doc 07 item. All four now resolved in this commit.

- **Doc 06 guards table.** New subsection "Guards against deploying an Enterprise stack" lists the four guards from ADR 0001 (demo.hcl, check-units.sh, Conftest profile.rego, Azure Policy Deny at the subscription scope) with their file paths and what each stops. Links to ADR 0001 for the interaction with the mg-prod rules.
- **`check-units.sh` Enterprise check.** New row in doc 06's checks table: "A list names an Enterprise-tagged stack folder" (guard 2). Also a second new row asserting every `require-*` policy definition carries the `profile = enterprise` condition, so a malformed policy that would match Demo resources is caught in CI.
- **`policy/profile.rego`.** Added as a Rego example in doc 07's plan-policy-tests section (guard 3). Fails any Demo plan whose resource changes include `tags.profile == "enterprise"`.
- **Doc 07 Enterprise module tests.** New "Enterprise modules" subsection under module unit tests: same `tests/` shape as Demo (plan-only, mock provider), fixtures tagged `profile = enterprise` to exercise the Enterprise-only rules, no `tests-integration/` run because that would need a real apply. The "validated, never deployed" wording from ADR 0001 is used verbatim.
- **Cost:** €0.

### Verdicts on the 2026-11 review points attributed to L4

| 2026-11 point | Verdict | Where resolved |
| --- | --- | --- |
| Key Vault naming contradiction (#2) | Agree; the `keyvault_name` annotation forces a stable name, the Demo cadence forces purge protection off | `L4-01` → ADR 0003 Proposed |
| Mock outputs for destroy (`M.mock-outputs`) | Agree; restricted to validate + plan | `L4-02` |
| Phase 1 scope creep (`M.phase-1-creep`) | Agree; split into v0.1a and v0.1b | `L4-03` |
| Infracost API key (`M.infracost`) | Agree; free tier and secret storage documented | `L4-04` |

### Path to Enterprise (per Demo shortcut in this layer)

| Demo shortcut | Enterprise counterpart | Change required | Rating |
| --- | --- | --- | --- |
| One profile, `demo.hcl`, listing Demo stacks only | Two profiles side by side: `enterprise.hcl` listing both the Demo stacks and the Enterprise ones (hub/firewall, hub/vpn, hub/dns-resolver, hub/ddos, prod/frontdoor, prod/redis, hub-dr/*, prod-dr/*, data/*) | Switch `profile = "demo"` to `profile = "enterprise"` in `root.hcl`; unassign guard 4 (the Deny on `profile = enterprise`) at the Demo subscription scope; nothing else | extension only |
| Modules in local paths during development, pinned to a Git tag once frozen | Same | — | already Enterprise-ready |
| Terragrunt `dependency` with `mock_outputs` for plan only | Same | — | already Enterprise-ready |
| Key Vault with stable name, purge protection off, purged at teardown (per ADR 0003) | Key Vault with stable name, purge protection on, 90-day soft delete, no teardown | Profile flips the two inputs on the `keyvault` module; no module change | extension only |
| CI runs on free GitHub Actions minutes on a public repo | CI runs on GitHub-hosted runners under a paid plan for a private Enterprise repo | Plan change only; the workflows themselves are unchanged | extension only |
| State in a single storage account in the single Demo subscription | State in a dedicated storage account in each environment's subscription; access through Entra ID only | Add one `terraform/bootstrap/<env>` per subscription; `root.hcl` already reads the state account name per environment (through `env.hcl`), so the lookup is by profile | extension only |
| `scripts/check-units.sh` enforces "no Enterprise stack in Demo list" | The same script enforces "every Enterprise stack is listed in `enterprise.hcl`" | Add a mode flag; the check is a mirror of the existing one | extension only |

No redesign required. All L4 extensions are profile flips, additional stacks or small check-script changes.

### Definition of done

- [x] Docs 05, 06, 07, 08 (KV annotation only), 11, 13 (KV section only), 14 (teardown + FinOps rows), 19, 20 (teardown one-liner), ADR 0001 read.
- [x] Every 2026-11 L4 point has a verdict.
- [x] All blocker / high findings resolved: `L4-01` by Proposed ADR 0003 plus doc edits; `L4-02` / `L4-03` / `L4-04` by direct doc edits.
- [x] Carry-forward from L1 addressed: doc 06 guards table + check-units.sh rows for guards 2 and the policy-condition check; `policy/profile.rego` example in doc 07; Enterprise module testing paragraph in doc 07.
- [x] One fact in one place: Key Vault lifecycle lives in ADR 0003; every other doc points at it. The guards table lives in doc 06, with ADR 0001 as the source of record for the interaction with mg-prod rules.
- [x] No new euro figures — all L4 changes are €0.
- [x] Path-to-Enterprise rated for every L4 Demo shortcut; all **extension only**.
- [x] Findings index and `progress.md` updated.

## L5 — AKS cluster

Docs read: [`01-overview.md`](../architecture/01-overview.md) (Kubernetes rows and the Cilium note), [`03-networking.md`](../architecture/03-networking.md) (CNI Overlay, node subnets and the AKS private DNS zone), [`04-governance-enterprise-layer.md`](../architecture/04-governance-enterprise-layer.md) (AKS operations bullet), [`05-iac-terragrunt.md`](../architecture/05-iac-terragrunt.md) (module versioning, provider pin), [`06-deployment-control.md`](../architecture/06-deployment-control.md) (`sizing` map and `use_spot`), [`11-security.md`](../architecture/11-security.md) (cluster-access, admission and network layers, accepted risks), [`14-cost-estimate.md`](../architecture/14-cost-estimate.md) (AKS lines), [`20-kickoff-prompt.md`](../architecture/20-kickoff-prompt.md) (AKS operations and provider pinning).

Session trace: on a normal session the dev AKS cluster is created with `private_cluster_enabled = true`, joins the hub-owned private DNS zone from L2, and comes up with Workload Identity, the OIDC issuer and the Azure Policy add-on all on at creation. The three medium findings are all shapes of the same risk — nothing explicit in the module (either in version pins or in behaviour-defining inputs), and one capacity risk: spot `D2as_v5` is routinely evicted and sometimes unavailable at creation in West Europe, which during a live demo is worse than paying €0.13/hour for the on-demand fallback.

### Findings

**L5-01 — Explicit AKS module inputs and a pinned `azurerm` minor** (medium)

Agree with the 2026-11 review. Doc 04's AKS operations bullet named the day-two settings (upgrade channel, maintenance windows, autoscaler, KEDA, VPA) but not the boolean inputs that define posture (`workload_identity_enabled`, `oidc_issuer_enabled`, `azure_policy_enabled`, `azure_rbac_enabled`, `local_account_disabled`, `private_cluster_enabled`, `enable_host_encryption`). A `null` or omitted input leaves the cluster to the provider's default of the day, and a provider default change between a dev run and a prod run would silently alter the posture. Doc 20 said `azurerm 4.x`, which inside `~> 4.x` can resolve to any minor the registry currently publishes; two sessions a week apart can run different minors.

- **Fix:** [`04-governance-enterprise-layer.md`](../architecture/04-governance-enterprise-layer.md) carries a new "AKS module — explicit inputs (never left to provider defaults)" bullet under "Should-have components". Every setting is written out with its explicit Demo value and a note on where the Enterprise profile flips it. The settings are: `kubernetes_version` pinned to a supported minor (e.g. `"1.30"`), `automatic_channel_upgrade = "patch"`, `node_os_channel_upgrade = "NodeImage"`, `workload_identity_enabled = true`, `oidc_issuer_enabled = true`, `azure_policy_enabled = true`, `role_based_access_control_enabled = true` with `azure_rbac_enabled = true` and `local_account_disabled = true`, `private_cluster_enabled = true` with `private_dns_zone_id` pointing at the hub-owned zone from L2, `sku_tier` profile-driven, `outbound_type` profile-driven; per-pool `enable_host_encryption = true`, `enable_node_public_ip = false`, `ssh_access = "Disabled"`. [`20-kickoff-prompt.md`](../architecture/20-kickoff-prompt.md) line 48 now says `azurerm = "~> 4.20"` (concrete minor chosen at phase 1a, bumped by a PR that re-runs every module test). [`05-iac-terragrunt.md`](../architecture/05-iac-terragrunt.md) Module versioning section carries a new "Provider pin" paragraph with the same rule for `azuread`, `kubernetes` and `helm`, and names the versions.tf shared template.
- **Cost:** €0. Doc changes only; the module's `tests/` covers each input with a negative test (per the definition of done in doc 07).

**L5-02 — Spot `D2as_v5` fallback and its cost** (medium)

Agree. Doc 06 already carried `use_spot = true` with a `PLATFORM_SPOT=false` override for live demos, but never priced the fallback, and never said why the fallback exists (eviction, creation unavailability). A live demo that waits on a flaky spot pool is worse than one that costs €0.13/hour more; the fix is to make the fallback obvious and cheap to reach for.

- **Fix:** [`06-deployment-control.md`](../architecture/06-deployment-control.md) carries a new "Spot capacity in Demo" paragraph after the sizing table. It names the two levers (per-session `PLATFORM_SPOT=false` for the recording; per-profile `use_spot = false` if eviction becomes a pattern across sessions), lists the prices from the same two sources already in doc 14 (Retail Prices API for spot, Azure Pricing Calculator for on-demand; both dated 26 November 2026), and gives the delta (+€0.13/hour on the €1.27/hour Demo total, about +€1.30 per 10-hour session; at most +€13 on the 10-interview worst case). [`14-cost-estimate.md`](../architecture/14-cost-estimate.md) adds one row to the 24/7 line-by-line table for the on-demand user-pool fallback (€123.80/month for 2× D2as v5) with a cross-link back to doc 06. The module itself does not grow a second pool; `use_spot` flips the one it already renders.
- **Cost:** €0 to document. The fallback costs +€0.13/hour and is already inside the Demo budget.

**L5-03 — Managed Azure CNI powered by Cilium: no L7, no FQDN, no Hubble** (medium)

Agree. Doc 01's Cilium note said only that managed Cilium "does not provide Cilium's own Gateway", which understated the gap. The managed CNI gives L3/L4 `NetworkPolicy` and the eBPF data plane, but not L7 `CiliumNetworkPolicy`, not FQDN egress policies, not Hubble, not ClusterMesh ([Microsoft docs, 26 November 2026](https://learn.microsoft.com/en-us/azure/aks/azure-cni-powered-by-cilium#limitations)). Three downstream consequences were unstated:

1. The platform cannot enforce "service A may only call `api.example.com`" inside the cluster. FQDN egress is handled at Azure Firewall in the Enterprise design; the Demo does not have one. No in-cluster FQDN policy is a documented limitation, not a bug.
2. L7 HTTP controls (path/method/header) have no in-cluster policy; they sit at AGC (for public ingress) and Kyverno (for admission-time rules on image, SBOM, provenance).
3. The module test must assert `apiVersion: networking.k8s.io/v1` for every NetworkPolicy, or a copy-pasted `cilium.io/v2` policy would validate at write-time and silently fail at runtime.

- **Fix:** [`01-overview.md`](../architecture/01-overview.md) "Cilium on AKS" note rewritten to list what managed Cilium does and does not provide, with the source and date and the three downstream consequences named; states both Demo and Enterprise use managed Cilium so Microsoft owns upgrades. [`11-security.md`](../architecture/11-security.md) K8s Network row now says L3/L4 only, names the in-cluster gap explicitly, and points at AGC and Kyverno plus Azure Firewall (Enterprise) as where the L7 and FQDN controls live. A new row in doc 11's "Enterprise controls not built (accepted risks)" table records the gap and the Enterprise substitutes at the Azure layer (Azure Firewall for FQDN, AGC and Kyverno for L7, Azure Firewall and VNet flow logs for Hubble-style visibility); bring-your-own Cilium is explicitly not a path offered by the platform, to keep one CNI across tiers. The `tests/` assertion on `networking.k8s.io/v1` is tracked by the L5-01 fix (every module input tested) and does not need a separate carry-forward.
- **Cost:** €0. Doc changes only.

### Verdicts on the 2026-11 review points attributed to L5

| 2026-11 point | Verdict | Where resolved |
| --- | --- | --- |
| AKS version pinning — `kubernetes_version`, upgrade channel, WI, OIDC issuer, Azure Policy, `azurerm ~> 4.x` to a concrete minor (`M.aks-version`) | Agree | `L5-01` |
| Spot `D2as_v5` fallback cost when `PLATFORM_SPOT=false` (`M.spot`) | Agree | `L5-02` |
| Azure CNI powered by Cilium: no L7/FQDN/Hubble; NetworkPolicy must stay on `networking.k8s.io/v1` (`M.cilium`) | Agree | `L5-03` |

### Path to Enterprise (per Demo shortcut in this layer)

| Demo shortcut | Enterprise counterpart | Change required | Rating |
| --- | --- | --- | --- |
| Free-tier AKS, single zone, one system node, spot user pool, `Standard_D2as_v5` | Standard tier with the uptime SLA, three zones, three on-demand system nodes, `Standard_D4as_v5` | Flip `sku_tier`, `zones`, `system_node_count` and `user_node_vm_size` in `enterprise.hcl`; the `aks` module reads all four as inputs | extension only (cluster rebuild — zones are fixed at creation, same seam as the L1-B1 rebuild case) |
| `outbound_type = "userAssignedNATGateway"` | `outbound_type = "userDefinedRouting"` through Azure Firewall | Flip `outbound_type` in the profile; same cluster-rebuild seam as above | extension only (cluster rebuild) |
| Managed Azure CNI powered by Cilium (L3/L4, no L7/FQDN/Hubble) | Same — managed Cilium in both tiers | L7/FQDN controls move to Azure Firewall, AGC and Kyverno; no CNI swap | extension only |
| `use_spot = true` by default with `PLATFORM_SPOT=false` for demos | On-demand system pool, optional spot user pool for burst workloads only | Flip `use_spot = false` in `enterprise.hcl`; module reads the input already | extension only |
| `kubernetes_version` pinned to a supported minor in the module; upgrades through a PR | Same | — | already Enterprise-ready |
| `azurerm = "~> 4.20"` pinned to one minor, bumped by a PR that re-runs every module test | Same | — | already Enterprise-ready |

Two shortcuts (zones and `outbound_type`) need a cluster rebuild from code to reach Enterprise, which is the same seam as the AKS case already called out in ADR 0001 and explicitly fine for this platform.

### Definition of done

- [x] Docs 01 (Cilium note), 03 (CNI overlay only), 04 (AKS operations bullet), 05 (module versioning), 06 (sizing + spot paragraph), 11 (Network row + accepted risks), 14 (AKS lines + spot fallback row), 20 (provider pin line) read.
- [x] Every 2026-11 L5 point has a verdict.
- [x] All medium findings resolved by direct doc edits (no ADR needed in L5).
- [x] One fact in one place: the full AKS-module input list lives in doc 04; the spot fallback cost delta lives in doc 06 with one priced row cross-linked from doc 14; the Cilium gap is named once in doc 01 and once in doc 11 (different angles — architecture versus security posture).
- [x] Every euro figure added has a source and date: on-demand D2as v5 at €0.0848/hour from the Azure Pricing Calculator on 26 November 2026, baseline spot at €0.0190/hour already in doc 14.
- [x] Path-to-Enterprise rated for every L5 Demo shortcut; all **extension only** (two require a cluster rebuild — same seam as ADR 0001).
- [x] Findings index and `progress.md` updated.

## L6 — Platform services

Docs read: [`08-deployment-workflow.md`](../architecture/08-deployment-workflow.md) (whole file, especially the cluster-secret bridge, Images from ACR only, and Where each job runs), [`11-security.md`](../architecture/11-security.md) (Identity and secrets row, Supply chain row, phase 3 "Images from ACR only"), [`13-storage-backup-dr.md`](../architecture/13-storage-backup-dr.md) (Key Vault DR section), [`14-cost-estimate.md`](../architecture/14-cost-estimate.md) (ACR Premium line, persistent-layer paragraph), ADR 0003 (persistent Key Vault), `bootstrap.md`.

Session trace: `hub/02-shared` creates ACR + the hub runner Container App in one Terragrunt apply. The runner must be able to run jobs on the hub subnet (private AKS, PE Key Vault, PE PostgreSQL), which means the Container App needs a container image, and the image can't live in the ACR the same apply is creating. ArgoCD on the mgmt cluster then has to authenticate to every spoke's private API with its own identity — the exec-provider stanza — and workloads on those spokes have to read secrets from Key Vault. Three problems here: how the runner starts (L6-05), how ArgoCD authenticates (L6-01), and how secrets land in pods (L6-02). ACR lifecycle is the fourth question (L6-04). Key Vault lifecycle (L6-03) was already answered in L4.

### Findings

**L6-01 — ArgoCD exec-provider auth to private AKS** (high)

Agree with the 2026-11 review. Doc 08 already carried the `execProviderConfig` shape (`argocd-k8s-auth azure`), but no `AZURE_*` env vars were spelled out, no ArgoCD version was pinned, and the review's caveat "Check the configuration against the pinned ArgoCD version before relying on it" was the only safety net. Without the env vars, `argocd-k8s-auth` reads from the pod's environment, which in a Workload Identity setup means `AZURE_CLIENT_ID`, `AZURE_TENANT_ID` and `AZURE_FEDERATED_TOKEN_FILE` must be set — and the ServiceAccount must carry `azure.workload.identity/use: "true"`. Any of those missing and the exec-provider fails at the first spoke reconciliation, after ArgoCD has already started: a silent failure mode that only shows up when the first Application syncs.

- **Fix:** [ADR 0004 — ArgoCD exec-provider auth to private AKS clusters](../adr/0004-argocd-exec-provider-auth.md), **Accepted** 2026-12-04. The exact stanza (every `AZURE_*` env var, the ServiceAccount annotations, the projected-token path, the role assignment on the spoke) lives in the ADR. ArgoCD pinned to **v2.12.x**. A smoke test (`scripts/smoke/argocd-exec.sh`) runs at the end of phase 3 and fails the phase if the exec-provider can't exchange a token. The four alternatives (local accounts, SP + secret in KV, `kubelogin` modes) are rejected in the ADR with reasons. Doc 08's one-line caveat is rewritten to point at the ADR; the cluster-secret code example is unchanged (the JSON stanza is already correct) but the ADR is now the single source of truth.
- **Cost:** €0. Managed identities and federated credentials are free.

**L6-02 — Secrets Store CSI driver, not External Secrets Operator** (medium)

Agree the question needs recording, disagree that the docs still contradict themselves — they have already converged on the Secrets Store CSI driver (docs 08, 11 and ADR 0003 all say so; no architecture doc mentions ESO). The finding is still "medium" because the *decision* was never written down, so every future reviewer re-opens the question.

- **Fix:** [ADR 0005 — Secrets delivery: Secrets Store CSI driver, not External Secrets Operator](../adr/0005-secrets-delivery-csi-not-eso.md), **Accepted** 2026-12-04. Records *why* CSI wins for this platform (first-party AKS add-on, no long-lived Kubernetes `Secret` by default, pod fails loudly on missing secret, per-workload scope, rotation already designed around it) and where ESO would win (none of those cases apply here). Reversible: a later switch to ESO is a Helm install plus a per-workload CR rewrite, no Azure change. Doc 11's K8s Identity-and-secrets row now carries a one-line pointer at the ADR.
- **Cost:** €0. The AKS add-on is free.

**L6-03 — Key Vault lifecycle** (high — already resolved in L4)

Already resolved by ADR 0003 — see L4. Key Vault moved into `_global/foundation`, names are stable, soft-deleted vaults don't accumulate because vaults are never destroyed in the first place, purge protection stays on in both Demo and Enterprise. The 2026-11 review's "cheaper Demo option" turned out to be "don't destroy them at all, they're free when idle". No L6 action.

**L6-04 — ACR cost and mirror cadence** (high)

Agree with the 2026-11 review that both symptoms are real (per-session Docker Hub pulls are slow and rate-limited; a persistent ACR Premium would blow the €500 budget), disagree with the implied binary. The fix is a third path: **ACR stays session-scoped; a free, persistent, signed-and-attested canonical copy lives in `ghcr.io/<owner>/<repo>`; the per-session hook copies from ghcr.io, not Docker Hub, using `oras cp` and `cosign copy`**. AKS still pulls only from ACR; the Azure Policy "images from ACR only" rule is untouched. Signatures travel with the image digest, so no re-signing happens per session.

- **Fix:** [ADR 0006 — ACR stays session-scoped; ghcr.io is the persistent upstream](../adr/0006-acr-session-scoped-ghcr-upstream.md), **Accepted** 2026-12-04. The five alternatives (keep Docker Hub as upstream; move ACR to persistent; split ACR tier; point AKS at ghcr.io; use ACR Connected Registry) are rejected in the ADR with reasons. The flow diagram shows ghcr.io as the once-per-upstream-tag signed store and ACR as the session-scoped rehydration target. Doc 08's "Images from ACR only" paragraph and the "Signing is keyless" bullet now describe the ghcr.io→ACR copy path; doc 11's phase-3 "Images from ACR only" row names the ADR; doc 14's persistent-layer paragraph records that ghcr.io adds €0.
- **Cost:** net €0. ACR Premium stays at €0.07/hour session-scoped; ghcr.io is free for the public repository; the `release-images` workflow adds about 2 minutes of free-tier GitHub Actions time per upstream release.

**L6-05 — Hub runner chicken-and-egg on first session** (blocker)

Agree with the 2026-11 review. The 2026-11 fix proposal ("Host runner image in ghcr/mcr for bootstrap") turns out to be the simplest answer, and the docs now carry it: the hub runner's Container App pulls `ghcr.io/actions/actions-runner:<digest>` directly on first creation. Container Apps is not subject to the AKS "images from ACR only" Azure Policy (that policy scopes to AKS clusters), so pulling from a public registry is allowed. This means `hub/02-shared` can create the runner in the same apply that creates ACR, without the runner needing to exist to populate ACR first. The `after_hook` on `02-shared` additionally mirrors the runner digest into ACR for air-gapped parity (per ADR 0006), but no resource depends on that mirror in the Demo.

- **Fix:** [`08-deployment-workflow.md`](../architecture/08-deployment-workflow.md) "Where each job runs" now carries a bullet "Runner image source — breaks the first-session chicken-and-egg" naming the ghcr.io digest, the reason Container Apps is outside the ACR-only policy scope, and the air-gapped mirror. No bootstrap.md change — L6-05 is a per-session problem (every session rebuilds ACR + the runner), not a phase-1 bootstrap problem.
- **Cost:** €0. Public ghcr.io pull; the runner was already an Azure Container Apps job in the original design.

### Verdicts on the 2026-11 review points attributed to L6

| 2026-11 point | Verdict | Where resolved |
| --- | --- | --- |
| ArgoCD `argocd-k8s-auth azure` exec-provider auth (#11) | Agree; needs an ADR | `L6-01` → ADR 0004 **Accepted** |
| Secrets layer list contradicts itself: KV+ESO vs Secrets Store CSI driver (prompt L6) | Already converged on CSI; needs the decision written down | `L6-02` → ADR 0005 **Accepted** |
| Key Vault lifecycle (prompt L6) | Already resolved | ADR 0003 in L4 |
| Registry rebuilt every session, Docker Hub rate limits, don't keep ACR Premium running (#19, prompt L6) | Agree with both symptoms; disagree with the binary — third path via ghcr.io as persistent upstream | `L6-04` → ADR 0006 **Accepted** |
| Hub runner chicken-and-egg on first session (#4) | Agree; fixed by sourcing the runner image from ghcr.io by digest | `L6-05` |

### Path to Enterprise (per Demo shortcut in this layer)

| Demo shortcut | Enterprise counterpart | Change required | Rating |
| --- | --- | --- | --- |
| Session-scoped ACR Premium, rehydrated from ghcr.io each session | Persistent ACR Premium with geo-replication, PE in every region, trust policies, Connected Registry at remote sites | Move the `acr` stack from `hub/02-shared` to `_global/foundation` with `prevent_destroy`; add geo-replication inputs; the ghcr.io copy path becomes a one-time load instead of a per-session hook | extension only |
| ArgoCD workload identity exec-provider via `argocd-k8s-auth azure` (ADR 0004) | Same | — | already Enterprise-ready |
| Secrets Store CSI driver with Workload Identity per workload (ADR 0005) | Same, plus the CSI driver's rotation-reconciler on every cluster (requires `enable-secret-rotation: "true"`) and per-secret role assignments instead of KV access policies | Flip `enable-secret-rotation = true` in the `aks` module's `key_vault_secrets_provider` block; switch the vault from access policies to Azure RBAC role assignments (profile-driven) | extension only |
| `hub/02-shared` ACR + runner Container App, session-scoped | Persistent hub runner scale-set or VMSS inside the hub VNet, image from persistent ACR | Replace the Container App resource with a VMSS-backed runner module; image source flips from ghcr.io to persistent ACR | extension only |
| One signing identity (`mi-ci-release`) using the GitHub OIDC issuer for keyless Cosign | Same, plus notarisation against a customer-held trust root | Add a notary-v2 signing step to the `release-images` workflow; Kyverno policy adds the customer trust root as an allowed issuer | extension only |

No redesign required. Every L6 extension is a profile flip, a module input flip or a resource-type swap behind the same module interface.

### Definition of done

- [x] Docs 08 (ACR-only, signing, runner image, exec-provider), 11 (Identity-and-secrets row, phase 3 ACR row), 13 (Key Vault DR unchanged), 14 (persistent-layer paragraph), ADR 0003 read.
- [x] Every 2026-11 L6 point has a verdict.
- [x] All blocker / high findings resolved: `L6-01` by ADR 0004; `L6-03` already by ADR 0003 (L4); `L6-04` by ADR 0006; `L6-05` by a doc fix in doc 08. Medium finding `L6-02` resolved by ADR 0005.
- [x] One fact in one place: exec-provider config lives in ADR 0004; secrets-delivery decision in ADR 0005; ACR lifecycle in ADR 0006; every other doc points at them.
- [x] No new euro figures — three new ADRs all €0 net.
- [x] Path-to-Enterprise rated for every L6 Demo shortcut; all **extension only**.
- [x] Findings index and `progress.md` updated.

## L7 — Workload contract and deployment control

Docs read: [`10-workload-contract.md`](../architecture/10-workload-contract.md) (whole file), [`11-security.md`](../architecture/11-security.md) (phase-4 passwordless bullet, accepted-risks), [`13-storage-backup-dr.md`](../architecture/13-storage-backup-dr.md) (Blob containers), [`14-cost-estimate.md`](../architecture/14-cost-estimate.md) (Managed Redis line), [`19-portfolio-delivery-plan.md`](../architecture/19-portfolio-delivery-plan.md) (phase 4), [`21-developer-experience.md`](../architecture/21-developer-experience.md) (golden path and self-service surface).

Session trace: Saleor pods start in phase 4 and need five things that cross the workload/platform line — a database password or a token (L7-01), a Django-behind-AGC settings set that avoids a CSRF 403 at the dashboard login (L7-02), a migration runner that doesn't race replicas and doesn't take 8 minutes on an empty database (L7-03), a chart that depends on a shared base (L7-04 — the base doesn't exist yet), somewhere to serve static files from (L7-05), and a Redis the Celery client can speak to (L7-06). All six are the first time real application concerns touch the platform docs.

### Findings

**L7-01 — Saleor + Entra ID PostgreSQL auth** (blocker)

Agree with the 2026-11 review. Doc 11 said "Saleor may need the password path unless its database settings are adapted; that is a workload decision, not a platform one" — true but unresolved, and a blocker because it means phase 4 cannot start without deciding. The root cause is psycopg (both `psycopg2` and `psycopg[binary]`): the AAD access token is a password-shaped string valid for about one hour, and neither driver has a first-class refresh hook. A sidecar or an upstream patch would make it work; both are outside the scope of a platform that only mirrors Saleor.

- **Fix:** [ADR 0007 — Saleor uses a password in Key Vault for PostgreSQL, not Entra ID](../adr/0007-saleor-postgresql-password-auth.md), **Accepted** 2026-12-04. The platform default stays Entra ID with Workload Identity; Saleor is the recorded exception, using `pg-admin-password` from Key Vault (already in `scripts/bootstrap/secrets.yaml` per ADR 0003), mounted through the Secrets Store CSI driver. Two alternatives (patching Saleor; a pgbouncer-with-token-refresh sidecar) rejected in the ADR with reasons. Doc 11's phase-4 bullet is rewritten: "Passwordless data access, where the driver supports it … Saleor is the one recorded exception today (ADR 0007)".
- **Cost:** €0. PostgreSQL Flexible Server dual-auth mode is free; Key Vault reads are inside the free grant.

**L7-02 — AGC + Django ingress contract** (high)

Agree. Doc 10 said nothing about the Django-side settings a workload behind AGC needs, and the 2026-11 review walked through how the dashboard login returns 403 CSRF without them. AGC terminates TLS and forwards HTTP with `X-Forwarded-*` headers; Django 4+ refuses `CSRF_TRUSTED_ORIGINS` without the scheme, and `request.is_secure()` returns `False` without `SECURE_PROXY_SSL_HEADER`. Any Django workload on this platform (not just Saleor) hits the same contract.

- **Fix:** [`10-workload-contract.md`](../architecture/10-workload-contract.md) carries a new "Ingress contract for Django behind AGC (Saleor)" subsection naming the four settings (`ALLOWED_HOSTS`, `CSRF_TRUSTED_ORIGINS`, `SECURE_PROXY_SSL_HEADER`, trusted-proxy IPs) with their exact values and the reason each one is needed. The phase-4 smoke test is extended to exercise the dashboard login end to end (TLS, CSRF, static assets) and fail the apply if it returns anything other than 200.
- **Cost:** €0. Doc change and one extra assertion in the smoke test.

**L7-03 — Migrations as PreSync hook plus a Blob seed restore** (high)

Agree with both halves of the 2026-11 review. The hook contract (PreSync, weight `-1`, `BeforeHookCreation`) was implicit in doc 10's one-line "ArgoCD PreSync hook Job"; empty-DB migrations per session were accepted silently and would cost 4–8 minutes of visible session time with the Saleor sample dataset.

- **Fix:** [ADR 0008 — Saleor migrations and seed data: PreSync hook plus a Blob seed restore](../adr/0008-saleor-migrations-and-seed-data.md), **Accepted** 2026-12-04. The hook annotations are explicit, the migrator runs `migrate --check` first and `migrate` only when the check fails, and the dev database bootstraps from `st-seed-<region>/seed/saleor-<version>.sql.gz` in Blob Storage (versioned, private endpoint). Expected end-to-end: about 30 seconds instead of 4–8 minutes per session. A one-time `refresh-seed` workflow rebuilds the seed when Saleor's version bumps. Two alternatives (migrations at container start; seed as a `ConfigMap`) rejected in the ADR with reasons. Doc 10's migrations row now points at the ADR.
- **Cost:** negligible — the seed container holds a few hundred MB of versioned Blob under €0.10/month.

**L7-04 — `platform-service-template` and `platform-chart` as planned, not built** (high)

Agree. Doc 21 described the scaffold step, the `platform-chart` base, the self-service surface and the dashboard rows as if both artefacts existed; they do not. The Demo currently has one workload (Saleor) and its chart lives directly under `gitops/workloads/saleor/chart/` without a shared base. A hiring manager reading doc 21 could reasonably believe the template is deployable today.

- **Fix:** [`21-developer-experience.md`](../architecture/21-developer-experience.md) now carries a one-paragraph "Status — planned, not built" note under the Scaffold step, says both artefacts land in phase 4 alongside the first consuming service, and marks the two matching rows in the self-service surface table as `(planned, phase 4)`. [`19-portfolio-delivery-plan.md`](../architecture/19-portfolio-delivery-plan.md) phase-4 row is rewritten to name both artefacts as phase-4 deliverables alongside ADRs 0007 and 0008 and the Django ingress contract.
- **Cost:** €0. The work moves into phase 4; no new Azure resource.

**L7-05 — Static files** (medium)

Agree. Doc 10 said nothing about how Saleor serves static files. The honest Demo answer is "bake into the image and serve with WhiteNoise" — already in Saleor's middleware list. No `django-storages`, no Blob-backed static bucket, no CDN; those are the Enterprise upgrade.

- **Fix:** [`10-workload-contract.md`](../architecture/10-workload-contract.md) carries a one-paragraph "Static files in the Demo" note after the ingress contract: the `release-images` workflow runs `collectstatic` in the image build, WhiteNoise serves the files, the Enterprise upgrade path is Blob or Front Door.
- **Cost:** €0 for the Demo. The static-files path adds a handful of megabytes to the image.

**L7-06 — Celery + Managed Redis: non-clustered policy only on Balanced/MO** (medium)

Agree. Doc 10 said "the non-clustered policy on small SKUs" — incorrect. Non-clustered is only available on the Balanced and Memory Optimized tiers of Azure Managed Redis; Flash and Compute Optimized are clustered-only. That lifts the Enterprise Redis floor from "small Standard tier" to Balanced B10 (minimum). The price line in doc 14 (`€180–400 (not confirmed)`) was understating.

- **Fix:** [`10-workload-contract.md`](../architecture/10-workload-contract.md) rewrites the Redis paragraph: non-clustered is Balanced/MO-only, Flash and CO are clustered-only, the Enterprise floor is Balanced B10. [`14-cost-estimate.md`](../architecture/14-cost-estimate.md) rewrites the Managed Redis line to `€220–450` (Balanced B10 ~€215/mo, Balanced B20 ~€430/mo; Retail Prices API, 26 November 2026) and the Enterprise total moves from `€5,220–7,450` to `€5,260–7,500`. The over-about-3-months table and the header line are updated to match.
- **Cost:** +€40–50/month on the Enterprise total; €0 on the Demo (in-cluster Redis).

### Verdicts on the 2026-11 review points attributed to L7

| 2026-11 point | Verdict | Where resolved |
| --- | --- | --- |
| Saleor + Entra ID DB auth (psycopg has no token refresh) (#7) | Agree | `L7-01` → ADR 0007 **Accepted** |
| AGC + Django ingress contract (#14) | Agree | `L7-02` |
| Saleor migrations and seed dataset (#15) | Agree | `L7-03` → ADR 0008 **Accepted** |
| `platform-service-template` and `platform-chart` as planned (#16) | Agree | `L7-04` |
| Static files for Saleor in Demo (`M.static`) | Agree | `L7-05` |
| Celery + Managed Redis tier and price (`M.redis`) | Agree | `L7-06` |

### Path to Enterprise (per Demo shortcut in this layer)

| Demo shortcut | Enterprise counterpart | Change required | Rating |
| --- | --- | --- | --- |
| Saleor uses a password in Key Vault (ADR 0007) | Same, until Saleor upstream or a sidecar supports AAD refresh; then Workload Identity like every other workload | Flip Helm value; drop the `SecretProviderClass` entry for the password | extension only (Saleor-specific) |
| Django ingress contract in Helm values (ADR-less; lives in doc 10) | Same, plus Front Door origin lock (`X-Azure-FDID` check) in front of AGC | Add `ALLOWED_HOSTS` entries for the Front Door host; the ingress stack adds the FDID check; see `03-networking.md` | extension only |
| Dev database seeded from Blob per session (ADR 0008) | Dev and QA seeded; prod bootstraps from a real restore drill (not the seed) | Flip `use_seed = false` in the prod Helm values | extension only |
| `platform-service-template` and `platform-chart` planned for phase 4 | Same two artefacts; one shared across many teams' service repositories | Promote the chart to a Helm registry; the template repo is already shared from phase 4 | extension only |
| Saleor static files baked into the image with WhiteNoise | Blob with static website hosting, served through Front Door's CDN | Switch to `django-storages` with the Azure backend; add a Blob container to the storage module; Front Door routes `/static/*` to Blob | extension only |
| In-cluster Redis for Celery (Demo) | Azure Managed Redis, Balanced B10 minimum, non-clustered policy, private endpoint, Entra ID auth | Add a `redis` module to the storage stack; flip the Helm value from in-cluster to Managed Redis; match the Celery broker URL to the single endpoint | extension only |

No redesign required. All L7 extensions are Helm values, module adds or chart dependency changes.

### Definition of done

- [x] Docs 10 (whole file), 11 (phase-4 bullet), 13 (seed container referenced), 14 (Managed Redis line and totals), 19 (phase 4 row), 21 (golden path + self-service surface) read.
- [x] Every 2026-11 L7 point has a verdict.
- [x] All blocker / high findings resolved: `L7-01` by ADR 0007; `L7-02` by doc 10 edit; `L7-03` by ADR 0008; `L7-04` by docs 19 + 21 edits. Medium findings `L7-05` and `L7-06` by direct doc edits.
- [x] One fact in one place: Saleor PostgreSQL password path in ADR 0007 (doc 11 points at it); migration and seed design in ADR 0008 (doc 10 points at it); Django-behind-AGC settings in doc 10 (phase-4 smoke test references it); Managed Redis tier floor in doc 10 (doc 14 references it).
- [x] Every euro figure added has a source and date: Balanced B10 ~€215/month and Balanced B20 ~€430/month from the Retail Prices API on 26 November 2026; Enterprise total moves to €5,260–7,500; Demo Redis is €0 (in-cluster).
- [x] Path-to-Enterprise rated for every L7 Demo shortcut; all **extension only**.
- [x] Findings index and `progress.md` updated.

## L8 — CI/CD and supply chain security

Docs read: [`08-deployment-workflow.md`](../architecture/08-deployment-workflow.md) ("Images from ACR only", "Ordering between applications"), [`11-security.md`](../architecture/11-security.md) (Kubernetes admission row, supply-chain row, phase 4 bullets), [`20-kickoff-prompt.md`](../architecture/20-kickoff-prompt.md) (workload-only scope line).

Session trace: a cluster is created, the Azure Policy add-on starts enforcing "images from ACR only" from the first pod, ArgoCD syncs the add-ons (cert-manager, Kyverno, the ALB controller, Alloy, kube-prometheus-stack) using **upstream** images mirrored into ACR by digest, Kyverno then comes up and starts enforcing *its* rules on *workload* pods. One L8 finding — the "signed-only from the first pod" claim earlier drafts carried — would break that trace: upstream platform images are not signed by this platform's `release-images` workflow, so a cluster-wide Kyverno signature policy would block every add-on from starting.

### Findings

**L8-01 — Kyverno enforcement scope: workloads versus platform** (blocker)

Agree with the 2026-11 review. Doc 20 line 64 already had the correct scope ("Kyverno enforces signed images from ACR only for workload namespaces; platform namespaces require ACR and a digest"), but docs 08 and 11 implied a cluster-wide "signed by our pipeline" rule — which is impossible for upstream platform images that this platform only mirrors by digest. The three claims that needed rewording were doc 08's "Kyverno adds signature verification once it is running", doc 11's admission row, and doc 11's supply-chain row.

- **Fix:** [`08-deployment-workflow.md`](../architecture/08-deployment-workflow.md) now carries a new "Kyverno enforcement scope: workloads versus platform" subsection right after "Images from ACR only", with a two-row table naming the exempt platform namespaces (`argocd`, `kyverno`, `cert-manager`, `azure-alb-system`, `monitoring`, `alloy`, plus every `kube-*` and `gatekeeper-system`). Policy selection is by namespace label (`platform.io/trust: upstream` for platform, `platform.io/trust: workload` for workload); a namespace created without either label is rejected by a third Kyverno policy, so the default is "no admission" rather than "silently workload". The "Ordering between applications" bullet is rewritten to say Kyverno adds *workload-namespace* verification once it is running, pointing at the new subsection. Doc 11's Admission row and Supply-chain row both say "workload namespaces only" and point at doc 08. Doc 11's "Rules" bullet also records that platform images are trusted by digest, with upstream Sigstore signatures as a later phase.
- **Cost:** €0. Doc change plus one additional Kyverno `ClusterPolicy` object (the "no label, no admission" guard); CI minutes already free.

### Verdicts on the 2026-11 review points attributed to L8

| 2026-11 point | Verdict | Where resolved |
| --- | --- | --- |
| Kyverno "signed-only from the first pod" is impossible for upstream platform images (#8) | Agree | `L8-01` |

### Path to Enterprise (per Demo shortcut in this layer)

| Demo shortcut | Enterprise counterpart | Change required | Rating |
| --- | --- | --- | --- |
| Kyverno workload policy: ACR digest + Cosign signature + SBOM + SLSA provenance, keyless with GitHub OIDC | Same, plus a customer-held notary root (Notary v2 / Ratify) as a second allowed issuer | Add the notary signature step to `release-images`; Kyverno policy adds the customer trust root as an additional required issuer | extension only |
| Kyverno platform policy: ACR digest only | Same **plus upstream Sigstore verification** for the projects that publish signatures (ArgoCD, Kyverno itself, cert-manager) — rule tightens from "digest only" to "digest + upstream signature" | Kyverno `verifyImages` block per upstream issuer (Fulcio, the project's keyless identity); staged per add-on so an un-signed upstream bump is caught | extension only |
| Label-driven scope: `platform.io/trust: upstream` / `workload` | Same, plus a fourth tier `platform.io/trust: customer` for customer-supplied private registries | New label value plus a matching `ClusterPolicy`; existing tiers unchanged | extension only |
| Mirror signatures travel with the digest via `cosign copy` (per [ADR 0006](../adr/0006-acr-session-scoped-ghcr-upstream.md)) | Same | — | already Enterprise-ready |

No redesign required.

### Definition of done

- [x] Docs 08 (Images from ACR only, Ordering between applications), 11 (admission row, supply-chain row, rules bullet), 20 (workload-only scope line) read.
- [x] Every 2026-11 L8 point has a verdict.
- [x] The one blocker finding resolved by direct doc edits (no ADR — the decision is a scope correction, not a trade-off between options).
- [x] One fact in one place: the scope split lives in doc 08's new subsection; doc 11 points at it from the admission and supply-chain rows; doc 20's one-line summary already matched.
- [x] No new euro figures; L8 adds no Azure cost.
- [x] Path-to-Enterprise rated for every L8 shortcut; all **extension only**.
- [x] Findings index and `progress.md` updated.

## L9 — Observability, SLOs, alerting, on-call

Docs read: [`12-observability.md`](../architecture/12-observability.md) (whole file), [`14-cost-estimate.md`](../architecture/14-cost-estimate.md) (FinOps / dashboards row), [`21-developer-experience.md`](../architecture/21-developer-experience.md) (SLO self-service row).

Session trace: ArgoCD installs kube-prometheus-stack on the management cluster, Prometheus scrapes everything, Grafana reads Prometheus and Loki and Tempo, engineers reach Grafana over `kubectl port-forward` because there is no ingress, and the Demo claims SLOs without saying how they are measured. Four findings — one tool to name (L9-01), one between-session-state question to answer honestly (L9-02), one Entra-redirect-URI to write out (L9-03), and one doc-to-doc consistency fix (L9-04).

### Findings

**L9-01 — SLO tool name and Saleor instrumentation** (high)

Agree with the 2026-11 review. Doc 12 said "SLO burn rates" but never named the tool; doc 21 pointed at `docs/slo/<service>.yaml` without saying what processes it. Three honest options — Sloth, Pyrra, OpenSLO — and the review called out that the Demo cannot measure the SLOs it declares without one. Saleor also emits no Prometheus metrics by default (Django doesn't), so even a perfect SLO tool would have no input.

- **Fix:** [ADR 0009 — SLO tool is Sloth; Saleor instruments with django-prometheus](../adr/0009-slo-tool-sloth-and-saleor-instrumentation.md), **Accepted** 2026-12-05. Sloth renders `docs/slo/<service>.yaml` to `PrometheusRule` at CI time (`.github/workflows/slo.yaml`) and the committed output lives in `gitops/addons/observability/slo/`; ArgoCD applies it like any other `PrometheusRule`. Saleor adds `django-prometheus` to the chart's image (`release-images` workflow installs the package; settings add it to `INSTALLED_APPS` and middleware) and exposes `/metrics`; a `ServiceMonitor` scrapes it. Celery uses `prometheus-client` with the multiprocess collector on a sidecar port. Two alternatives rejected in the ADR (Pyrra for its controller-plus-CRD overhead, raw OpenSLO without a renderer). Docs 12 and 21 point at the ADR.
- **Cost:** €0. Sloth is a CLI run in CI; django-prometheus adds about 5 MB to the Saleor image.

**L9-02 — Loki and Tempo state between sessions** (high)

Agree. Doc 12 said "long-term data in Blob Storage" at two places but never broke down what actually survives teardown versus what is lost. A session that destroyed the management cluster and brought it up again would have Grafana show partial data for a window with no warning; a reviewer could reasonably assume all three stores are durable because "Blob" is mentioned.

- **Fix:** [`12-observability.md`](../architecture/12-observability.md) carries a new "What survives teardown for the self-hosted stores" table, one row per store (Prometheus, Loki, Tempo), with three columns: what is in Blob (persists), what is lost on teardown, and the first-query behaviour of a new session. The honest headline: **metrics are session-scoped, logs and traces persist across sessions through Blob with a known-small loss window.** Loki's boltdb-shipper index and chunks both land in `st-obs-<region>/loki/` (schema v13); Tempo's blocks land in `st-obs-<region>/tempo/`; WAL in both stores is lost at destroy. Blob versioning is on so a corrupt object can be reverted. This matches the restore-test discipline in [Storage, Backup and DR](../architecture/13-storage-backup-dr.md) — no change to that doc was needed because the storage account is already in its data inventory; only doc 12 was ambiguous.
- **Cost:** €0. Blob already in the Demo cost table; the extra Loki index objects are small (tens of MB per session).

**L9-03 — Grafana sign-in redirect URI and root_url** (medium)

Agree. Doc 12 said "Sign-in uses Grafana's native Entra ID (`azuread`) provider" and nothing else. Entra requires an exact redirect URI; getting that wrong is a 30-minute debug session on first sign-in. The two Demo access paths — `kubectl port-forward` and `az aks bastion` + `kubectl port-forward` — both bind `localhost:3000`, so one redirect URI covers both.

- **Fix:** [`12-observability.md`](../architecture/12-observability.md) now specifies, right under the Grafana bullet: `root_url = http://localhost:3000/` with `serve_from_sub_path = false`; the Entra app lists exactly one redirect URI (`http://localhost:3000/login/azuread`) registered as a "Web" platform (the one that accepts `localhost`); `grafana-oidc-client-secret` sits in Key Vault as an `external: true` entry per [ADR 0003](../adr/0003-persistent-key-vault.md); client ID, tenant ID and group claims live in the Helm values. Bastion-tunnel access uses the same URI because `kubectl port-forward` still binds `localhost:3000` whether or not a Bastion tunnel is layered underneath.
- **Cost:** €0. Entra app registration is free; one more entry in the externally-provided secrets list.

**L9-04 — Doc 12 vs doc 14: Grafana data sources** (low)

Agree, with a smaller correction than the headline suggested. Doc 12 said "Grafana has no Azure Monitor data source in this stage"; doc 14 FinOps row said "A Grafana dashboard from OpenCost per environment and namespace; Azure Cost Analysis views saved per `env` tag". The two are not actually contradictory — OpenCost emits Prometheus metrics and Grafana scrapes Prometheus, and Azure Cost Analysis views sit in the portal, not in Grafana — but the wording let a reader believe Grafana reads Azure cost directly.

- **Fix:** [`14-cost-estimate.md`](../architecture/14-cost-estimate.md) Dashboards row now reads: "A Grafana dashboard from OpenCost per environment and namespace (OpenCost emits Prometheus metrics; Grafana scrapes Prometheus, not Azure Monitor directly); Azure Cost Analysis views saved per `env` tag **in the Azure portal** (Cost Management, not Grafana); daily cost exports to persistent Blob Storage".
- **Cost:** €0.

### Verdicts on the 2026-11 review points attributed to L9

| 2026-11 point | Verdict | Where resolved |
| --- | --- | --- |
| SLO tool not named and Saleor not instrumented (#13 — SLO half) | Agree | `L9-01` → ADR 0009 **Accepted** |
| Loki/Tempo state on a platform destroyed every session (#13 — observability-state half) | Agree | `L9-02` |
| Grafana sign-in redirect URI and root_url (#17) | Agree | `L9-03` |
| Doc 12 vs doc 14 Grafana/Cost dashboards (L.grafana) | Agree with the readability fix, disagree with the "contradiction" framing — the two were consistent, just worded ambiguously | `L9-04` |

### Path to Enterprise (per Demo shortcut in this layer)

| Demo shortcut | Enterprise counterpart | Change required | Rating |
| --- | --- | --- | --- |
| SLOs as YAML rendered by Sloth at CI time (ADR 0009) | Same; same tool, same files, same `PrometheusRule` output | — | already Enterprise-ready |
| Saleor emits metrics via django-prometheus; ServiceMonitor scrapes | Same | — | already Enterprise-ready |
| Metrics are session-scoped (Prometheus not configured for remote-write) | Managed Prometheus or Prometheus with remote-write to a persistent VM / Grafana Cloud when metrics must span the Enterprise migration | Add `remote_write` block to Prometheus values; the persistent target is an ADR of its own | extension only |
| Grafana sign-in over `kubectl port-forward` to `localhost:3000` with one Entra redirect URI | Azure Managed Grafana with Entra ID built in and the same Entra groups (`grp-grafana-viewers`, `grp-grafana-editors`, `grp-grafana-admins`) mapped to Managed Grafana roles — no redirect URI to manage | Already in doc 12's Target stage; migration path is documented there | extension only |
| Loki boltdb-shipper + chunks in Blob; WAL loss window at teardown | Same, plus a Private Link Service in front of the stores so Managed Grafana can read them | One `ServiceType: LoadBalancer` annotation per store; module change is already captured in doc 12's Migration path | extension only |
| OpenCost dashboards in Grafana; Azure Cost Analysis in the portal | Same, plus the AKS cost analysis add-on on Standard-tier clusters | Flip the add-on on in the `aks` module per profile | extension only |

No redesign required.

### Definition of done

- [x] Docs 12 (whole file), 14 (Dashboards row), 21 (SLO row) read.
- [x] Every 2026-11 L9 point has a verdict.
- [x] All high findings resolved: `L9-01` by ADR 0009; `L9-02` by a doc 12 edit. Medium `L9-03` and low `L9-04` by direct doc edits.
- [x] One fact in one place: SLO tool lives in ADR 0009; the between-session-state table lives in doc 12; the Grafana sign-in URI lives in doc 12; the OpenCost / Azure Cost Analysis split lives in doc 14 with a pointer at doc 12.
- [x] No new euro figures; L9 adds no Azure cost.
- [x] Path-to-Enterprise rated for every L9 shortcut; all **extension only**.
- [x] Findings index and `progress.md` updated.

## L10 — Backup, DR, storage

Docs read: [`13-storage-backup-dr.md`](../architecture/13-storage-backup-dr.md) (whole file), [`14-cost-estimate.md`](../architecture/14-cost-estimate.md) (Backup for AKS line — carried forward to L12-08 for the scenarios table).

Session trace: in a normal session the platform is destroyed at the end, so point-in-time restore, Azure Backup for AKS and the weekly `pg_dump` all run against resources that do not exist long enough for any backup to take, retain, or be restored from across sessions. Doc 13 described these as if they were real ongoing operations, which read like an overstatement to anyone who noticed the one-session-at-a-time cadence. The L10 fix is to be explicit: cross-session proofs run in a dedicated **restore test session** and nowhere else.

### Findings

**L10-01 — Backup and restore require a dedicated session** (high)

Agree with the 2026-11 review. The three concrete claims that read as wrong on a per-night-destroy platform:

- "7-day point-in-time restore" — technically true on the server, but PITR data is deleted with the server, so no PITR from yesterday's session exists today.
- "Weekly `pg_dump`" — prod lives a few hours a day; "weekly" is literally impossible.
- "Azure Backup for AKS, prod, 3 namespaces" (doc 14 cost line) — the vault lives inside the session; one forced backup proves the mechanism but not the cross-session durability.

- **Fix:** [`13-storage-backup-dr.md`](../architecture/13-storage-backup-dr.md) carries a new "The restore test session" subsection (right after the "Proving recovery" table) describing a dedicated two-hour session scheduled monthly: seed PostgreSQL, record `t0`, wait 10 min for PITR history to build, simulate a bad migration (DROP TABLE), trigger PITR to a new server, switch the connection secret and verify, run one `pg_dump` to Blob, force one Azure Backup for AKS cycle plus a namespace restore, exercise blob-versioning recovery, record every RPO/RTO, destroy. Four honest caveats are written down so the results file does not overstate: the PITR window tested is the 10 min between seed and bad-migration (not 7 days), the vault lifetime is one session (not cross-session like Enterprise), `pg_dump` runs "once per restore test session" (not weekly), and the whole playbook runs from the hub runner. The "Proving recovery" table marks every cross-session test with "(restore test session)". "In the Demo build" and the phase 6 row in the Phases table are rewritten accordingly; the Rules bullet now says cross-session backups are proven in a restore test session, not in normal sessions. Cost per restore test session is about **€2.50–3.00** (two hours at €1.27/hour); carried forward to L12 for the Cost Estimate scenarios table (L12-08).
- **Cost:** +€2.50–3.00 per scheduled run; well inside the Demo budget.

### Verdicts on the 2026-11 review points attributed to L10

| 2026-11 point | Verdict | Where resolved |
| --- | --- | --- |
| Azure Backup for AKS restore drill, PostgreSQL PITR and weekly `pg_dump` all assume the platform exists between sessions — rewrite as a dedicated "restore test session" (#18) | Agree | `L10-01` |

### Path to Enterprise (per Demo shortcut in this layer)

| Demo shortcut | Enterprise counterpart | Change required | Rating |
| --- | --- | --- | --- |
| Backup vault per build, soft-delete off, created and destroyed in each restore test session | Persistent Backup vault with locked immutability, geo-redundant storage, cross-region restore | Move `prod/backup` from session-scoped to persistent (`_global` or a `prod-persistent` stack); flip soft-delete to `AlwaysOn` and apply the immutability lock in the Enterprise profile | extension only |
| PITR tested over a 10-minute window in one session | PITR tested over the real 7-day window across two sessions days apart | Same test script, different schedule — a two-part restore test session sequence (produce today, restore in six days) | extension only |
| `pg_dump` runs once per restore test session, not weekly | `pg_dump` runs as a real weekly `CronJob` in the `prod/backup` namespace | Add the `CronJob` to the Enterprise Helm values; no module change | extension only |
| Azure Backup for AKS forced-cycle restore in-session | Daily scheduled backups with 35-day retention, vaulted and cross-region | Flip the backup policy's schedule and retention inputs in the Enterprise profile | extension only |
| Dev/prod media LRS with versioning + soft delete | Prod media RA-GZRS with versioning + PITR for block blobs + change feed | Profile flip on the storage module's `redundancy` input | extension only |
| Geo-redundant backup off for Demo PostgreSQL (can only be chosen at creation) | On for Enterprise prod at creation | Profile flip; one of the few "rebuild from code" seams already called out in ADR 0001 | extension only (server rebuild) |
| In-region DR drill only (same-session restore) | Regional DR drill with `hub-dr` + `prod-dr` + geo-restored PostgreSQL + Front Door cut-over | Build `hub-dr` / `prod-dr` stacks per ADR 0001; run the drill under the gated workflow | extension only |

No redesign required.

### Definition of done

- [x] Doc 13 (whole file) and doc 14 (Backup for AKS line) read.
- [x] Every 2026-11 L10 point has a verdict.
- [x] The one high finding resolved by direct doc edits (no ADR — the fix is an operational pattern, not a trade-off between options).
- [x] One fact in one place: the restore test session lives in doc 13; "In the Demo build" and Phase 6 both point at it; the Rules bullet names it; L12-08 is the carry-forward for the cost scenarios table in doc 14.
- [x] Every euro figure added has a source and date: €2.50–3.00 per restore test session derived from the existing €1.27/hour Demo rate (26 November 2026 pricing).
- [x] Path-to-Enterprise rated for every L10 shortcut; all **extension only** (one requires a server rebuild — same PostgreSQL seam already called out in ADR 0001).
- [x] Findings index and `progress.md` updated.

## L11 — Security posture and compliance mapping

Docs read: [`11-security.md`](../architecture/11-security.md) (whole file), [`04-governance-enterprise-layer.md`](../architecture/04-governance-enterprise-layer.md) (mg-prod rules paragraph), [`16-automated-remediation.md`](../architecture/16-automated-remediation.md) (what the agent may do; database connection problems).

Session trace: the posture is already strong on the Demo side; the L11 work is about honesty and recognition. Honesty: the Enterprise code is validated by CI with a mocked provider and Conftest, not applied to Azure — no doc should read like it was tested in a cluster. Recognition: a German customer's first security-conversation question is usually "which clauses of DSGVO / ISO 27001 / BSI IT-Grundschutz do you cover?" — the platform maps to most of them, and that map should exist on one page without claiming certification. One small but visible correction: the remediation agent's approval list mentioned "fail over PostgreSQL", which is a drill, not a remediation.

### Findings

**L11-01 — Compliance mapping, informational** (medium)

Agree with the 2026-11 review. The platform already satisfies most of the clauses a German customer asks about — private networking, least-privilege identity, audit logging, restore discipline — but nowhere in the docs maps the controls to the frameworks. A reviewer or auditor's first question is "which clauses?" and a doc that says "we're careful about security" is not an answer.

- **Fix:** [`11-security.md`](../architecture/11-security.md) carries a new "Compliance mapping (informational, no certification claim)" section after the accepted-risks table, with one row per framework clause: **DSGVO** (Art. 5(1)(f), 25, 30, 32, 33, 44–49), **ISO 27001:2022** (A.5.15, A.5.23, A.5.25, A.5.30, A.8.2, A.8.9, A.8.24, A.8.28), **BSI IT-Grundschutz** (ISMS.1, OPS.1.1.3, OPS.1.1.5, OPS.1.2.2, OPS.1.2.5, SYS.1.5, SYS.4.5, DER.2). Each row names the platform control that satisfies the clause — the identity model, private endpoints, PITR, the restore test session, Defender CSPM, policy-as-code, and so on. An explicit "no certification is claimed" opener; a closing paragraph names what BaFin and healthcare customers additionally need (CMK, Sentinel, a signed DPA with Microsoft) — all already in the accepted-risks table above. The BSI row in that table now points at the new section.
- **Cost:** €0. Doc change.

**L11-02 — Enterprise claims and their proof** (high)

Agree, with one caveat: no doc says "tested in Azure" about an Enterprise component anywhere in the current state, but doc 04 did carry the phrase "real, tested code" in the mg-prod rules paragraph, which a careless read could stretch into the wrong claim. The 2026-11 review was right that the project needs *one explicit place* that pins the "validated, never deployed" vocabulary and names what is proved versus what is not.

- **Fix:** [`11-security.md`](../architecture/11-security.md) carries a new "Enterprise claims and their proof" section before the accepted-risks table, with a five-row table: Enterprise module logic (proved by `terraform test` + Conftest; not proved for Azure acceptance); Enterprise policy rules (proved by Conftest + Azure Policy assignment; not proved because Guard 4 keeps the tag out of the Demo subscription); Enterprise component interaction (proved by Terragrunt `run --all -- plan` against mocks; not proved by a real apply); regional DR (shape proved, RTO/RPO not tested — marked in `docs/dr/results.md`); zone-redundant HA (inputs proved, failover not tested — marked in results). The section fixes the project vocabulary in one place: **"validated, never deployed"** for Enterprise, **"deployed and validated"** for Demo, **"not tested"** for DR and zone-failover scenarios. [`04-governance-enterprise-layer.md`](../architecture/04-governance-enterprise-layer.md) mg-prod-rules paragraph rewritten: drops "real, tested code" and replaces it with a more careful sentence that names the Conftest tests and the Azure Policy assignment, plus a pointer at the new doc 11 section.
- **Cost:** €0. Doc change.

**L11-03 — Remediation agent must not fail over PostgreSQL** (low)

Agree. [`16-automated-remediation.md`](../architecture/16-automated-remediation.md) listed "fail over PostgreSQL" among approval-needed actions. Zone-redundant HA (Enterprise) does failover by itself; a manual failover is a drill, not a reactive remediation; the agent's role in a Demo PostgreSQL (single-zone) outage is to wait and retry, not to act.

- **Fix:** doc 16's "Needs approval" row rewritten to list only PR-based rollback and PgBouncer restart; adds "**PostgreSQL failover is not on this list:** zone-redundant HA handles zone failover automatically and a forced manual failover is a drill, not a reactive remediation". The connection-problems triage list now reads "the agent never *triggers* a failover, it only observes" in step 5.
- **Cost:** €0. Doc change.

### Verdicts on the 2026-11 review points attributed to L11

| 2026-11 point | Verdict | Where resolved |
| --- | --- | --- |
| Add a short compliance mapping for DSGVO, ISO 27001 and BSI IT-Grundschutz (prompt L11) | Agree | `L11-01` |
| Enterprise claims not provable: "validated, never deployed" vs "tested in Azure" (#20) | Agree | `L11-02` |
| `automated-remediation.md`: drop "fail over PostgreSQL" from approval list (L.remediation) | Agree | `L11-03` |

### Path to Enterprise (per Demo shortcut in this layer)

| Demo shortcut | Enterprise counterpart | Change required | Rating |
| --- | --- | --- | --- |
| Compliance mapping is informational, no certification claim | Same mapping, with Microsoft under a signed DPA, customer attestation (ISO 27001 SoA, BSI IT-Grundschutz certification, BaFin / BAIT evidence) | Signed DPA; customer procures the audit; the mapping table in doc 11 is the starting document | extension only |
| "Validated, never deployed" for Enterprise modules | "Deployed and validated" once a one-off validation deploy of the highest-risk components runs in `rg-ci-test` or a disposable subscription | Add a `tests-integration/` run to the firewall, DNS Private Resolver and Front Door modules; cost is measured and recorded in results.md | extension only, with a one-off cost line |
| Remediation agent not deployed (Enterprise anyway) | Agent runs continuously, with tuned alerts and the policy outside the model | Separate ADR per [`16-automated-remediation.md`](../architecture/16-automated-remediation.md) | extension only |
| PostgreSQL in Demo is single-zone (Burstable) | Zone-redundant HA on Enterprise prod | ADR 0001 seam: inputs already in the module; rebuild from code at creation | extension only (server rebuild) |

No redesign required.

### Definition of done

- [x] Docs 04 (mg-prod rules paragraph), 11 (whole file), 16 (approval row and triage) read.
- [x] Every 2026-11 L11 point has a verdict.
- [x] All high findings resolved: `L11-02` by direct doc edits (new section in doc 11 + tightening in doc 04). Medium `L11-01` and low `L11-03` by direct doc edits.
- [x] One fact in one place: the project's "validated, never deployed / deployed and validated / not tested" vocabulary lives in doc 11's new "Enterprise claims and their proof" section; the compliance mapping lives in doc 11's new "Compliance mapping" section; both are linked from doc 04.
- [x] No new euro figures; L11 adds no Azure cost.
- [x] Path-to-Enterprise rated for every L11 shortcut; all **extension only** (one requires a server rebuild — same PostgreSQL seam already in ADR 0001).
- [x] Findings index and `progress.md` updated.

## L12 — Cost, governance, data platform, roadmap

Docs read: [`14-cost-estimate.md`](../architecture/14-cost-estimate.md) (whole file), [`15-data-platform.md`](../architecture/15-data-platform.md) (price lines), [`19-portfolio-delivery-plan.md`](../architecture/19-portfolio-delivery-plan.md) (phases), [`20-kickoff-prompt.md`](../architecture/20-kickoff-prompt.md), [`README.md`](../architecture/README.md) (portfolio page section + per-phase file list). Eight findings in L12 — two are blockers (one drafted here as a Proposed ADR pending engineer decision; one Accepted), four are high/medium, two are low.

Session trace: a reviewer who has read L1–L11 sees a technically coherent platform and asks the three remaining questions — "what's actually built versus documented?", "will any of this run if the engineer stops looking?", "what happens if the portfolio page moves?" — plus one question about honest cost reporting. L12 answers all four, and ties off the two carry-forward items from earlier layers (L10's restore test session, L12's scope ADR).

### Findings

**L12-01 — Scope vs budget ADR** (blocker)

Agree, and this is the one still-open ADR in the review. The three options (stop after phase 4; build 1–3, document 4+; collapse mgmt into dev) are all honest responses to the €500 budget. The recommendation is **Option A — stop after phase 4**, with phases 5–6 as design + one recorded promotion-demo session.

- **Fix:** [ADR 0010 — Delivery scope against the €500 budget](../adr/0010-delivery-scope.md), **Proposed** and pending Platform engineer decision. All three options laid out with costs, portfolio consequences and risks; Option A recommended because the budget supports it and the "does it work?" question is only answered by seeing a workload run. Option B saves €70–210 at the cost of a running application; Option C saves ~€30–50 at the cost of the mgmt/workload-cluster separation the architecture is built around.
- **Cost:** Option A estimate is €240–475 (updated in doc 14 after adding the monthly restore test session and the one-off promotion demo session, both L10/L12-08 carry-forwards).
- **Waiting on:** engineer's decision on ADR 0010.

**L12-02 — Hub persistent vs rebuilt per session** (blocker)

Agree the question needs recording, disagree that both options need a full trade-off: a persistent hub would carry ~€290/month in meters that are not demonstrated (NAT ×3, ACR Premium, mgmt-cluster node pool, Bastion if left on) — more than half the project budget to **not** rebuild the hub. The 30–40 minute `up.sh` start is the cost paid in session wall time; it is cheap against the budget.

- **Fix:** [ADR 0011 — The hub is rebuilt per session; `_global` is the only persistent layer](../adr/0011-hub-rebuilt-per-session.md), **Accepted** 2026-12-05. Locks in the pattern: `_global/foundation`, `_global/governance`, `_global/monitoring` + Key Vaults (ADR 0003) + ghcr.io canonical store (ADR 0006) + the state account. Everything else is rebuilt. Two alternatives rejected (persistent hub; persistent mgmt cluster only). The ADR exists mainly to stop a future session from drifting toward "leave the mgmt cluster running overnight".
- **Cost:** €0. Current design already assumes this.

**L12-03 — "Not priced, watch for" section in doc 14** (high)

Agree. The hourly figure is honest for meters-on-the-clock items but hides five classes of "would hit the bill if conditions change": GitHub Actions minutes (free today because the repo is public), Log Analytics past the daily cap, partial-hour billing on a failed destroy, Docker Hub rate limits (mostly resolved by ADR 0006's ghcr.io path; kept as a brace), NAT Gateway data processing past 100 GB/month.

- **Fix:** [`14-cost-estimate.md`](../architecture/14-cost-estimate.md) carries a new "Not priced, watch for" section after the Scenarios table, with one row per item: why it isn't in the hourly line, and the specific condition that would move it onto the bill. The section is explicitly written so a reviewer sees the shape of the bill, not only the hourly line.
- **Cost:** €0. Doc change.

**L12-04 — Azure-side leftover alert** (high)

Agree. The existing "evening leftover-resources workflow" runs on GitHub Actions; if Actions is disabled, the workflow is broken or the engineer is on holiday, nothing fires.

- **Fix:** [`14-cost-estimate.md`](../architecture/14-cost-estimate.md) now names an Azure Monitor **log-based alert rule** in `_global/monitoring` that runs every 4 hours and matches any resource outside the persistent allow-list (`rg-shared-tfstate`, `rg-global-*`, `rg-ci-test`) that has existed for more than 2 hours. Routes to the same Teams webhook as the security alerts. Priced at ~€1.50/month in West Europe (26 November 2026 list price, alert rules bill per rule per month, not per fire). Budget alerts remain a second rail. Both are notify-only.
- **Cost:** +€1.50/month in the persistent layer; folded into the "Persistent layer between sessions" paragraph.

**L12-05 — Kickoff prompt trimmed to 25 lines** (medium)

Agree. The 97-line prompt duplicated content that now lives in `CLAUDE.md` (standing rules), in `docs/adr/` (every decision), in the architecture docs themselves (component catalogs, repository layout, every convention), and in `docs/review/progress.md` (ongoing review state). A long kickoff prompt gets ignored by the agent and is annoying to scan for humans.

- **Fix:** [`20-kickoff-prompt.md`](../architecture/20-kickoff-prompt.md) rewritten to 25 lines. Keeps: how the agent and engineer work, which files hold the facts (docs/architecture/, docs/adr/, docs/review/progress.md, delivery plan), scope rule (Demo only, Enterprise never deployed), where per-session variables live (`_profiles/demo.hcl`; `PLATFORM_SPOT` and `PLATFORM_BASTION` are the two per-session overrides). Drops: the full repository-layout tree, the per-phase bullet list, every convention duplicated from doc 05/07/08/11/13 (now linked instead), the CIDR and SKU values (now where they belong — in `demo.hcl`). The one new instruction is to read `docs/review/progress.md` first when continuing a review session.
- **Cost:** €0. Doc change.

**L12-06 — Data platform unverified claims** (low)

Agree. Two price lines in doc 15 — "Mirroring €0" and "VNet data gateway €0 extra" — were not independently verified against the current Microsoft pricing pages, and the file already carried hedging language on one of them ("Confirm before quoting"). A reviewer catching an unverified €0 reads the rest of the price table with suspicion.

- **Fix:** [`15-data-platform.md`](../architecture/15-data-platform.md) Mirroring row and VNet-data-gateway row both now carry an explicit **"Not verified"** note with the exact Microsoft Learn URL to check (`learn.microsoft.com/fabric/database/mirrored-database` and `learn.microsoft.com/fabric/security/security-vnet-data-gateway-overview` respectively). The verification is a few-minutes task before a customer quote; today the honest state is "unverified".
- **Cost:** €0. Doc change; a later verification session may raise either line and should update the Enterprise total.

**L12-07 — Portfolio page cross-repo SPOF** (low)

Agree. The README prominently links `mmrajput.github.io/project-portfolio/projects/azure-platform-engineering` — a path owned by a *different* repository. A renamed project folder or a deleted file on that side silently breaks every inbound link, and the drift shows up only through a cold recruiter click.

- **Fix:** [`README.md`](../architecture/README.md) now carries a "Cross-repo link check" paragraph naming `.github/workflows/portfolio-link-check.yaml` as a scheduled daily + on-main-push workflow that `curl --head --fail`s the portfolio URL and fails on anything other than HTTP 200. The drift lands in this repository's Actions tab, not through a broken recruiter link.
- **Cost:** €0. GitHub Actions on a public repo is free.

**L12-08 — Restore test session in the cost scenarios** (medium, carried from L10)

Agree. L10 introduced the monthly restore test session at ~€2.50–3.00 per run; doc 14's Scenarios table had no row for it.

- **Fix:** [`14-cost-estimate.md`](../architecture/14-cost-estimate.md) Scenarios table gains two new rows: "Restore test sessions" (one per month during the build, two during interviews, €10–20 total) and "Promotion demo session" (one recorded 10-hour session with Bastion and Defender on, €13–16, per ADR 0010 Option A). The total band moves from €215–440 to €240–475. The doc 14 header line, the "Demo build on demand" line in the over-3-months table, the README and the doc 06 spot-fallback paragraph are updated to match.
- **Cost:** the new figures land inside the €500 hard limit. The top of the band (€475) leaves only €25 of margin, matching the honest statement in the doc.

### Verdicts on the 2026-11 review points attributed to L12

| 2026-11 point | Verdict | Where resolved |
| --- | --- | --- |
| Scope vs budget ADR (most important) (#1, prompt L12) | Agree; recommend Option A | `L12-01` → ADR 0010 **Proposed** |
| Hub persistent or rebuilt per session (#9) | Agree; rebuilt — the trade-off is not actually close | `L12-02` → ADR 0011 **Accepted** |
| Cost omissions (#12 — first half) | Agree | `L12-03` |
| Leftover-resources safeguard (#12 — second half, prompt L12) | Agree | `L12-04` |
| Kickoff prompt too long (`M.kickoff-length`) | Agree | `L12-05` |
| Data platform unverified claims (L.data-platform) | Agree | `L12-06` |
| Portfolio page SPOF (L.portfolio) | Agree | `L12-07` |
| Restore test session in cost scenarios (#18, L10 carry-forward) | Agree | `L12-08` |

### Path to Enterprise (per Demo shortcut in this layer)

| Demo shortcut | Enterprise counterpart | Change required | Rating |
| --- | --- | --- | --- |
| Rebuild hub per session (ADR 0011) | Persistent hub in the hub subscription, Firewall-based egress, mgmt cluster running continuously, Azure Managed Grafana as the primary dashboard tool | Terragrunt move from `hub/*` to `_global/hub/*` with `prevent_destroy`; follow the Managed Grafana migration in [Observability](../architecture/12-observability.md); the mgmt-cluster separation stays | extension only |
| €500 hard budget with on-demand sessions | Customer-funded, 24/7, €5,260–7,500/month (see Enterprise reference in doc 14) | Business decision; the code is already profile-driven | extension only |
| Kickoff prompt + `CLAUDE.md` for one engineer | Team onboarding doc + CODEOWNERS + required-reviewers (ADR 0002 extension) | Add CODEOWNERS; flip required-reviewers on the prod environment; expand the kickoff into an onboarding page | extension only |
| Portfolio page in a separate GitHub Pages repository | Vendored into this repo under `diagram/` *or* hosted under the customer's domain | Move the HTML in or set up a custom-domain CNAME; the CI link check already exists | extension only |
| Monthly restore test session (€2.50–3.00/run) | Weekly or bi-weekly drill with the Enterprise persistent Backup vault, geo-restore to the DR region | Schedule flips; the playbook in doc 13 is the same | extension only |

No redesign required.

### Definition of done

- [x] Docs 06 (spot-fallback paragraph), 14 (whole file — scenarios, FinOps, Not-priced-watch-for, persistent-layer paragraph), 15 (price lines), 19 (phase 4 row), 20 (kickoff prompt), README (portfolio paragraph + Demo cost header) read.
- [x] Every 2026-11 L12 point has a verdict.
- [x] All blocker / high findings resolved: `L12-01` by Proposed ADR 0010 pending decision; `L12-02` by Accepted ADR 0011; `L12-03` and `L12-04` by doc 14 edits. Medium `L12-05` and `L12-08` by direct doc edits; low `L12-06` and `L12-07` by direct doc edits.
- [x] One fact in one place: the scope options live in ADR 0010; the hub-lifecycle decision lives in ADR 0011; the "not priced, watch for" list lives in doc 14; the portfolio link check lives in README; the restore test session cost line lives in doc 14 with a pointer at doc 13.
- [x] Every euro figure added has a source and date: Azure Monitor log alert rule ~€1.50/month in West Europe (26 November 2026 list price); NAT Gateway data processing €0.045/GB beyond 100 GB/month (same source); every other new figure is derived from existing €1.27/hour Demo rate or €0.019/hour spot rate already in the doc.
- [x] Path-to-Enterprise rated for every L12 shortcut; all **extension only**.
- [x] Findings index and `progress.md` updated.

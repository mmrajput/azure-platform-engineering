# Critical Review: Azure Platform Engineering

## The headline problem

**Docs claim "built"; repo contains only `.gitkeep`s.** `terraform/`, `gitops/`, `.github/workflows/`, `diagram/` are all empty. Both READMEs' status tables say Demo is built. If a recruiter clones this today, the credibility hit is immediate. Fix this before anything else.

---

## 🔴 Blockers — fix before writing a single line of Terraform

### 1. Scope vs budget is unfeasible as planned
One engineer, €500, destroy-nightly, needs to ship: hub+spoke, AKS+Cilium+WI, ACR+Cosign+Trivy+Syft, Kyverno+Azure Policy, kube-prometheus+Loki+Tempo+Alloy, Grafana+Entra SSO, ArgoCD+AppProjects, cert-manager+AGC, Secrets Store CSI, KEDA, Terragrunt 15+ stacks, Saleor chart (4 workloads + Celery + migrations), PITR tests, Backup for AKS, FinOps tooling, SLO tooling, image signing for upstream + workload, DR drills, prompt-injection-safe remediation agent, Fabric data platform, MCP integrations.

At €1.27/hour, ~500 build hours = €635 in compute alone. **You will finish phase 2 at week 10 with €300 spent and no running cluster.**

**Fix:** Commit now to the "stop after phase 4" escape hatch. Alternatively drop self-hosted observability → Azure Monitor + Managed Grafana for Demo, OR drop AGC → NGINX ingress. Pick one; write the ADR before touching Terraform.

### 2. Key Vault naming contradicts itself across docs
`06-deployment-control.md` says "Key Vault name carries a per-build suffix" (to dodge soft-delete). `08-deployment-workflow.md` writes a stable `keyvault_name` annotation into the ArgoCD cluster secret that ApplicationSets depend on. These are mutually exclusive. With purge protection on (your 11-security.md), per-build vaults accumulate indefinitely — 250-vault/region limit hits in month 8.

**Fix:** Stable name per environment, `purge_protection_enabled = false`, `soft_delete_retention_days = 7`, call `az keyvault purge` in `down.sh`. Verify your `mg-landingzones` policy doesn't force purge protection on.

### 3. AKS Private DNS zone — who owns it?
`03-networking.md` says AKS creates it. `08-deployment-workflow.md` says `hub/01-network` creates it. Mutually exclusive modes. With custom zone, the cluster identity needs `Private DNS Zone Contributor` *before* `az aks create` or creation fails. Stale A records from destroyed clusters block re-registration.

**Fix:** Move `privatelink.<region>.azmk8s.io` to `_global/foundation` (persistent). Hub only links it to VNets. Add `down.sh` cleanup of stale A records.

### 4. Hub runner chicken-and-egg at first session
`08` says hub stacks run on GitHub-hosted runners because the hub runner doesn't exist yet. But `03-mgmt-cluster` needs the hub runner (private AKS API), and the runner image lives in ACR which was just created. First session: no image → no runner → no mgmt cluster. No bootstrap path is documented.

**Fix:** Host runner image in ghcr/mcr for bootstrap, or run `03-mgmt-cluster` on GitHub-hosted with a temporary public API (ugly). Write `bootstrap.md`.

### 5. Claude Code permission ruleset contradicts the test workflow
`18-claude-code-setup.md`: `Bash(terraform plan *)` is in **deny**, yet CLAUDE.md + testing doc describe plan-based flows. `Bash(terraform test)` allowed but `terraform test -chdir=…` (the real form in a multi-module repo) will prompt. `terraform init` without `-backend=false` not allowed — routine setup prompts. The deny glob `Bash(terraform test *tests-integration*)` won't match the way the author expects.

**Fix:** 30-min dry-run of permissions against the actual command stream. Rewrite allow/deny. Allow local `terraform plan` scoped via the `sp-claude-reader` identity.

### 6. Repo has no Claude configuration at all
Doc 18 describes `CLAUDE.md`, `.mcp.json`, `.claude/settings.json` as "committed to the repo." None exist. Kickoff prompt doesn't instruct Claude to create them first — it jumps to `terraform/bootstrap`.

**Fix:** Phase 1, row 1: create CLAUDE.md + `.claude/` from doc 18's templates. Row 2: validate hooks. Then Terraform.

### 7. Saleor + Entra ID DB auth doesn't actually work
Doc 11 says "passwordless by default" and casts Saleor's password fallback as "a workload decision." It's not — Django's `psycopg` has no first-class Entra token support; tokens expire at ~1h; Django's connection pool won't refresh them. The app starts fine, dies mid-session.

**Fix:** ADR now: Saleor uses password-in-Key-Vault via CSI. Change doc 11's posture claim to "passwordless where the driver supports it."

### 8. Kyverno "signed-only, from the first pod" is impossible
Kyverno itself is an image. ArgoCD, kube-prometheus-stack (15+ images), cert-manager — none have Cosign signatures from your Fulcio with your OIDC subject. Either you skip verification for platform namespaces (unstated large exception), or re-sign every upstream image per session (slow).

**Fix:** Explicitly document that `verify-images` applies only to `policy.platform/verify=strict` namespaces. List the exempt platform namespaces.

### 9. Hub: persistent or rebuilt per session?
The `_global` list in doc 20 doesn't include the hub VNet or hub cluster, but doc 20 also says "destroying prod affects the hub." If hub is rebuilt, add ~45 min to every session startup and the €1.27/hr figure is wrong. If persistent, hub AKS alone busts the hourly budget.

**Fix:** ADR before Phase 3. Pick one and update the cost model + status table.

---

## 🟠 High — will stall you mid-build if ignored

### 10. OIDC federated credentials
- No subject-claim pattern specified anywhere. `environment:<env>` requires the workflow `environment:` declaration — forgetting yields cryptic 400s.
- Max 20 federated credentials per app registration; 4-5 envs × (plan/apply/destroy/PR) = limit.
- GitHub private repos soft-limit ~5 environments.

**Fix:** List every federated credential by name, subject, scope in the deployment doc. Use user-assigned MIs (20 creds per identity) split per environment. Manual-approval on `_global`.

### 11. ArgoCD exec-provider auth to private AKS unresolved
Doc 08 flags this as unresolved. `argocd-k8s-auth azure` needs a specific WI setup: ArgoCD application-controller SA annotated `azure.workload.identity/client-id`, pod labeled `azure.workload.identity/use`, federated credential mapping to `system:serviceaccount:argocd:argocd-application-controller`, ArgoCD ≥ 2.11. **Spike this before Phase 3.** Write the ADR with exact config.

### 12. Cost estimate omits real line items
Missing: GitHub Actions minutes (private repo, matrix builds, Renovate), Log Analytics ingestion bursts during apply storms (silently breaks diagnostics when the cap fires), partial-hour billing on failed destroys (one stuck Postgres over a weekend ≈ €30+), Docker Hub rate limits on image mirror (100/6h anonymous), NAT Gateway data processing.

**Fix:** Add "Not priced, watch for" subsection. Add a persistent alert: *"any resource outside `_global` RGs after 02:00"* — this is the actual budget safeguard, more important than any other alert.

### 13. Observability vs destroy-nightly
Loki/Tempo "long-term data in Blob" needs the ring/index state preserved too — currently assumed on ephemeral PVC. Dashboards will have gaps or errors. SLO files use undefined schema (Sloth? Pyrra? openslo?) and Saleor isn't instrumented with `django-prometheus` — **the Demo cannot measure the SLOs it declares.**

**Fix:** Pick Sloth or pyrra, commit a working `slo.yaml` example, instrument Saleor. Loki in single-binary mode with `boltdb-shipper` state in Blob only, or accept session-scoped observability.

### 14. AGC + Django (Saleor) ingress contract missing
Saleor needs `ALLOWED_HOSTS`, `CSRF_TRUSTED_ORIGINS`, `SECURE_PROXY_SSL_HEADER`. Nowhere in docs. Dashboard login will 403 on CSRF.

**Fix:** Add "Public ingress contract" section to doc 10 with the exact env vars + template. Test dashboard login in Phase 4 smoke.

### 15. Saleor migrations as PreSync hook on fresh DB every session
60-120s on empty PG 16, plus seed fixtures = 2-3 min burned at session start before anything renders. PreSync hooks run on *every* sync, not just first.

**Fix:** `helm.sh/hook-weight` ordering + `hook-delete-policy: BeforeHookCreation`. Write an ADR for canonical seed dataset via `pg_restore` from Blob.

### 16. `platform-service-template` and `platform-chart` claimed as existing — they don't
Doc 21 reads as if both ship today. Both are substantial deliverables (own CODEOWNERS, versioning, CI). Not in any phase plan.

**Fix:** Either schedule as Phase 4 tickets or demote DevEx doc to "aspirational." Do not demo "golden path" without the template.

### 17. Grafana SSO on `kubectl port-forward` won't work
Doc 12: Grafana uses Entra OIDC provider but has no ingress. OIDC redirect URIs are fixed per app registration. Redirect must be `http://localhost:3000/login/azuread` + `root_url` must match.

**Fix:** Pin `GF_SERVER_ROOT_URL=http://localhost:3000` in Helm values. Document the app registration redirect URI as a known concession.

### 18. Destroy-nightly breaks several "proof" claims
- Azure Backup for AKS restore drill (phase 6 proof) requires ≥24h of scheduled backups — impossible on nightly destroy
- PITR requires source server to still exist — requires a dedicated 20+ min "restore test session"
- Weekly `pg_dump` cron has nothing to connect to between sessions

**Fix:** Move Backup-for-AKS restore drill and weekly pg_dump to Enterprise column. Add "restore test session" row to cost scenarios (~€16).

### 19. Image signing bootstrap: ACR rebuilt every session
Doc 08: "ACR is rebuilt every session" contradicts the image-mirror + signing workflow treating ACR as persistent. Re-mirroring 40-80 images per session hits Docker Hub rate limits (100/6h anon) and burns 10-40 min of session time.

**Fix:** Move ACR to `_global/foundation` as persistent (~€1.5/day empty = €45/mo, offset by not re-mirroring). Update doc 08.

### 20. Enterprise claims not provable
Modules take Enterprise inputs with mock-provider unit tests + Conftest against plan JSON. That proves *plans* are compliant, not that Azure accepts the apply (Firewall Premium quotas, Front Door origins, DNS Private Resolver endpoint limits).

**Fix:** For Firewall + zone-redundant Postgres + Front Door, do a single one-off deploy during Phase 6 under a dedicated Enterprise smoke budget; record logs/screenshots; destroy. Or acknowledge "designed-not-deployed" per component.

---

## 🟡 Medium — fixable during build

- **NAT Gateway cost trap:** 3 × ~€0.045/hr + data = ~€0.14/hr across 100 sessions = €28 in NATs alone. Verify ACR is via private endpoint so pulls skip NAT. Consider single hub NAT shared via UDR.
- **Azure CNI Powered by Cilium:** No L7 policies, no FQDN egress policies, no Hubble, no ClusterMesh. If you need those, BYOC Cilium. Add module test asserting NetworkPolicy uses `networking.k8s.io/v1` only.
- **AKS version pinning:** Nothing pinned. Set `kubernetes_version` explicit, `automatic_channel_upgrade = "patch"`, `workload_identity_enabled`, `oidc_issuer_enabled`, `azure_policy_enabled` all explicit. Pin `azurerm ~> 4.x` to concrete minor.
- **Spot capacity:** `D2as_v5` spot flaky in West Europe. Document fallback cost impact when `PLATFORM_SPOT=false`.
- **Entra ID P2 trial:** 30 days. Build will exceed. Test fallback path *before* Phase 2. Video the PIM flow once as portfolio evidence.
- **Branch protection + solo engineer:** GitHub blocks self-approval. Decide: second account (declare as concession) or "recommended" not "required" reviews with an ADR.
- **State bootstrap chicken-and-egg:** Policy exemption at `mg-landingzones` must exist *before* state account creation. Write `bootstrap.md` with the manual one-time ordering.
- **Policy propagation delay:** 5-30 min. If `_global/governance` is recreated, first 30 min of session apply without enforcement (false green). `prevent_destroy` on `_global` is already planned — add a post-apply smoke that waits for policy eval.
- **Kickoff prompt too long:** ~90 lines on every session. Cut to ~25 lines; move CIDRs/SKUs to `_profiles/demo.hcl`.
- **`sp-claude-reader` with Cost Management Reader:** Scoped at subscription — exposes every other resource in your personal sub.
- **Phase 1 scope creep:** State backend + foundation + monitoring + release-please + full CI + all ADRs before any resource. Split v0.1 → v0.1a (state + minimal CI) + v0.1b (rest).
- **Infracost needs API key:** Document the free-tier dependency and secret storage.
- **Mock outputs for `destroy`:** `mock_outputs_allowed_terraform_commands = [… "destroy"]` lets stacks destroy with mock IDs — orphans VNet-zone links. Restrict to `["validate", "plan"]`.
- **Static assets:** No `collectstatic` or `django-storages` story. Bake statics into the image for Demo.
- **Celery + Managed Redis:** "Non-clustered policy" only on Balanced/MO tiers; prices in doc 14 don't reflect this.

---

## 🟢 Low — cleanup

- README counts "20 topic files"; actual is 21
- Doc 12 vs doc 14: Grafana "no Azure Monitor data source" vs OpenCost + Azure Cost dashboards
- 15-data-platform.md "€0 extra" for VNet data gateway is unverified
- Fabric "free up to 2 TB" — trigger word in interviews
- Automated-remediation doc: drop "fail over PostgreSQL" from approval list (Azure HA handles automatically)
- Portfolio page is cross-repo single point of failure — vendor into `diagram/` or add a CI check
- `block-prod.sh` parsing is defeatable via `bash -c`, `sh <(...)`, etc. — mark as cosmetic, not a security boundary

---

## What to do this week (before writing any Terraform)

1. **Fix the README status tables** — mark everything "Planned (phase N)." Add "Status: in build" banner. Remove or stub the `diagram/index.html` reference.
2. **Commit the Claude config** — `CLAUDE.md`, `.claude/settings.json`, `.mcp.json`, hooks — from doc 18. Dry-run the permission ruleset against your actual command stream for 30 min and fix allow/deny.
3. **Write 4 ADRs**:
   - Scope: stop-after-phase-4 vs drop-observability vs drop-AGC
   - Hub: persistent vs per-session
   - Saleor DB: password-in-KV (not Entra)
   - Kyverno verify-images scope (workload-only, list exempt namespaces)
4. **Spike `argocd-k8s-auth azure` with WI** on your pinned ArgoCD version. Nothing else matters if this doesn't work.
5. **Resolve the Key Vault + Private DNS zone + ACR lifecycle contradictions** across docs 03/05/06/08. One fact, one place.
6. **Add the budget-safeguard alert**: *resources outside `_global` RGs existing after 02:00*. This matters more than any PIM alert.
7. **Budget 3 full up/down cycles** as Phase 1 acceptance criteria before moving to Phase 2. Record in `docs/cost/sessions.md`.

The design is high quality — genuinely among the better solo portfolio designs I've seen. The failure mode you're heading toward isn't bad engineering, it's **finishing week 10 at €300 spent with beautiful docs and no running cluster.** The fixes above are the ones that actually reduce that risk.

---

## Implementation Time Estimate (Solo + AI)

Assuming you drive Claude Code well — AI doesn't shorten `az aks create` waits, Azure debugging loops, or decision-making.

| Phase | Solo + AI (focused hours) |
|---|---|
| v0.1 Foundation | 40–80h |
| v0.2 Governance | 30–60h |
| v0.3 Hub + mgmt cluster + observability | 80–150h (hardest: ArgoCD WI + DNS + AGC) |
| v0.4 Saleor live in dev | 60–120h |
| v0.5 Promotion to prod | 30–60h |
| v0.6 SRE: SLOs, load, backup drills | 40–80h |
| **Total (full scope)** | **~280–550 focused hours** |

**Calendar time:**
- Full-time (40h/week): **2–4 months**
- Part-time (10–15h/week): **5–10 months**
- Evenings only (6–8h/week): **9–18 months**

**If you take the stop-at-phase-4 cut recommended above:** ~200–350 hours → 1.5–3 months full-time, 4–6 months part-time. This is the realistic target for the €500 budget.

### Where AI actually saves time (~40–50%)
- Terraform module scaffolding, Helm values, workflow YAML, Conftest rules
- Writing tests and docstrings
- First-pass debugging of known error messages
- ADR drafts

### Where AI barely helps
- Azure provisioning waits (AKS 10 min, AGC 5–10 min, policy propagation 30 min) — unchanged
- Debugging OIDC + Workload Identity + ArgoCD cross-system issues — Claude will lie confidently about the right YAML; you will iterate
- Destroy failures requiring manual Azure Portal cleanup
- Preview-service quirks (AGC BYO mode, Fabric private link) where docs lag reality
- Decision-making — ADRs still need your judgment

### The real warning
AI makes you fast enough to over-build. The 21-doc scope is already 2× what's buildable on €500. Without a hard scope cut, you'll ship v0.3 beautifully, run out of budget at v0.4, and have a half-finished repo. **The scope ADR matters more than any tooling choice.**

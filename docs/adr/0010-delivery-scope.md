# ADR 0010 — Delivery scope against the €500 budget

- **Status:** Accepted
- **Decided by:** Mahmood Rajput, 2026-12-05
- **Applies to:** L12 (scope vs budget), [`19-portfolio-delivery-plan.md`](../architecture/19-portfolio-delivery-plan.md), [`14-cost-estimate.md`](../architecture/14-cost-estimate.md) (Scenarios)

Revised 2026-12-07.

**Terminology note (ADR 0012), 2026-12-07:** read "Demo" (as platform label) as "Base Edition" and "Enterprise" (as edition) as "Enterprise Edition"; the profile-based design is replaced after ADR 0012. "Demo session" / "promotion demo session" references in this ADR mean live sessions (showing the platform to a hiring manager or customer), not the edition name.

## Decision

**Option A — stop after phase 4.** Build phases 1–4 end to end; keep phases 5–6 in the repository as design only (ADRs, docs, module seams) and show them through the walkthrough plus one recorded "promotion demo session". Options B and C below are recorded as rejected.

### Option A — Stop after phase 4 (recommended)

Build phases 1–4 end to end: `v0.1a` state → `v0.1b` foundation → `v0.2` governance → `v0.3` hub + first cluster → `v0.4` workload live in dev. Phases 5 (promotion) and 6 (SRE) stay in the design: ADRs, module seams, documentation, and **one recorded "promotion demo session"** that briefly stands up prod, cuts a dev→prod digest promotion, runs one `scripts/smoke/prod.sh`, and tears down. That session is in the cost estimate as the "promotion demo" row; it is not repeated weekly.

- **Cost:** €215–440 in Demo charges (the top of the band includes 10–20 interview demo sessions); well inside the €500 limit. One promotion demo session costs ~€16 (10 hours with Bastion and Defender on).
- **What the portfolio shows:** the full architecture doc set, every ADR, deployed and timed dev, one recorded prod cutover, the restore test session results, and the cost per session file. Phase 5 and 6 contents are credible as *documented* because the module seams (ADR 0001) and the tests exist.
- **Risk:** no live Enterprise-shaped prod to show on-demand. Mitigated by the recorded cutover and by the test evidence.

### Option B — Build 1–3, document 4+

Build phases 1–3 (through hub and first cluster). Phase 4 (workload live in dev) and later stay in docs with the recorded demo as above. 

- **Cost:** €145–230 (the "Build and recording total" line in doc 14, phases 1–2 ~€10, phases 3–4 ~€45–80 — Option B stops at the phase-3 end of that band). Lower than Option A by about €70–210.
- **What the portfolio shows:** architecture and governance in place but no running application. A hiring manager reads the Saleor chart and the release-images workflow without seeing a pod come up.
- **Risk:** the "a workload actually runs on this" claim becomes "the workload was designed to run on this". For a platform-engineering portfolio, that is a meaningful step down.

### Option C — Thinner phase 3 with ArgoCD on the dev cluster

Collapse the management cluster into the dev cluster: one AKS cluster per session (dev), with ArgoCD and the observability stack running on it alongside the workload. Keep phase 4 as planned.

- **Cost:** saves one AKS Free-tier cluster per session (~€0.15/hour from the three-system-node line), about €30–50 total over the build.
- **What the portfolio shows:** the "GitOps management cluster separate from workload clusters" pattern — a real Enterprise habit — is no longer visible. A reviewer asks "where's the management cluster?" and the answer is "collapsed for cost".
- **Risk:** blurs the hub / spoke / mgmt distinction the design is built around. The small cost saving is not worth the pedagogical cost.

## Why A over B and C

- **The portfolio question "does it work?"** is answered yes only when a workload is seen running. Option B answers "the design would work"; Option A answers "the design works". The gap matters more than the €70–210 saving.
- **The budget already supports A.** The measured hourly rate (€1.27, or €1.62 with Bastion+Defender) and the €215–440 total put Option A inside the €500 hard limit with margin.
- **The one recorded cutover replaces live phase-5 availability.** It is the smallest honest step from "built dev, documented prod" to "built dev, shown prod".
- **Option C is a false saving.** The mgmt-cluster separation is called out in the architecture, in doc 11's ArgoCD hardening, in doc 12's observability split, and in the cluster-secret bridge of doc 08. Collapsing it rewrites those stories.

Short summary: *"I stopped the live build after phase 4, kept the design for 5–6, and recorded one prod cutover. Phases 5–6 are credible because the module seams, the Conftest rules and the restore test session all exist. The €500 budget gets spent on 'running dev', not on 'running prod 24/7'."*

## Consequences

- **Code impact:** none. The scope decision gates *what* is built; the delivery plan in [`19-portfolio-delivery-plan.md`](../architecture/19-portfolio-delivery-plan.md) is updated once A is accepted to mark phases 5 and 6 as "design + recorded demo", and `14-cost-estimate.md` adds the "promotion demo session" row to its Scenarios table.
- **Budget:** chosen option A keeps the total inside €215–440 + ~€16 for the one promotion demo = €230–460, with the €500 limit covering the top of the band with a thin margin.
- **Reversible:** picking A does not prevent a phase-5 build later on the same code; it changes only what is demonstrated during this project.

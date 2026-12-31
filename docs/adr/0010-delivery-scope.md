# ADR 0010 — Delivery scope against the €500 budget

- **Status:** Accepted
- **Decided by:** Mahmood Rajput, 2026-12-05
- **Applies to:** [`19-delivery-plan.md`](../architecture/19-delivery-plan.md), [`14-cost-estimate.md`](../architecture/14-cost-estimate.md) (Scenarios)

Revised 2026-12-07.
Revised 2026-12-08: wording shortened; decision unchanged.
Revised 2026-12-22: release names `v0.1a` and `v0.1b` read `v0.1.0-a` and `v0.1.0-b` per [ADR 0017](0017-release-tag-scheme.md); shortened to Decision and Consequences; decision unchanged.
Revised 2026-12-31: cost figures follow the prod PostgreSQL on General Purpose ([ADR 0021](0021-prod-postgresql-general-purpose.md)): €1.60 per hour (€1.94 with Bastion and Defender), €173–392 plus about €19 for the walkthrough; decision unchanged.

## Decision

**The live build stops after phase 4.** Phases 1–4 are built end to end: `v0.1.0-a` state → `v0.1.0-b` foundation → `v0.2` governance → `v0.3` hub and first cluster → `v0.4` workload live in dev. Phases 5 (promotion) and 6 (SRE) stay as design: ADRs, docs and module seams, shown through the walkthroughs and **one recorded promotion walkthrough**. That session stands up prod, cuts one dev→prod digest promotion, runs `scripts/smoke/prod.sh` and tears down. It is a row in the cost estimate and is not repeated weekly.

Cost is €173–392 in Base Edition charges (the top of the band includes 10–20 live sessions), plus about €19 for the promotion walkthrough (10 hours with Bastion and Defender on). The delivery covers the full architecture doc set, every ADR, a deployed and timed dev environment, one recorded prod cutover, the restore test session results and the per-session cost file. Phases 5 and 6 are credible as documented because the module seams ([ADR 0001](0001-base-and-enterprise-editions.md)) and their tests exist. The risk is that there is no live Enterprise-shaped prod to show on demand; the recorded cutover and the test evidence cover it.

Why this over the alternatives:

- **Build 1–3 only, document 4+** costs €145–230, about €70–210 less, but then no workload ever runs. "The design would work" is a meaningful step down from "the design works" for a reference implementation, and the budget already supports phase 4.
- **Collapse the management cluster into the dev cluster** saves about €30–50 over the build, but removes the separate management cluster that the architecture, the ArgoCD hardening in doc 11, the observability split in doc 12 and the cluster-secret bridge in doc 08 all rely on. The saving is not worth rewriting them.
- The measured rate (€1.60 per hour, €1.94 with Bastion and Defender) puts the chosen scope inside the €500 hard limit.

*"The live build stops after phase 4; phases 5–6 are design and recorded walkthrough. The €500 budget is spent on running Base Edition dev, not on running prod 24/7."*

## Consequences

- No code impact. The decision gates what is built. `19-delivery-plan.md` marks phases 5 and 6 as "design + recorded walkthrough", and `14-cost-estimate.md` has the "promotion walkthrough" row in its Scenarios table.
- Budget: €173–392 plus about €19 for the one promotion walkthrough is €192–412, so the €500 limit covers the top of the band with €88 of margin, enough for one rehearsal of the walkthrough (about €19) before it is recorded.
- Reversible: a phase-5 build later runs on the same code. The decision changes only what is built and run continuously.

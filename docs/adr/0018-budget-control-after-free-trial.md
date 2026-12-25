# ADR 0018 — Budget control after the free trial

- **Status:** Proposed
- **Decided by:**
- **Drafted by:** Claude, 2026-12-24 (AB#59)
- **Applies to:** the sandbox subscription, `_global/foundation` (budgets), `_global/monitoring` (action group).
- **Requirement IDs:** CON-03 (€500 hard budget), FR-09 (cost visible; "Phase 1: budget alert fires"), NFR-10 (cost per environment).
- **Relates to:** [ADR 0016](0016-sandbox-region-sweden-central.md) (asks for this ADR), [ADR 0001](0001-base-and-enterprise-editions.md) guard 4, [14-cost-estimate.md](../architecture/14-cost-estimate.md).

## Context

The sandbox is an Azure free trial. Its credit ends about 2027-01-08. While the trial lasts, Azure stops spending when the credit runs out. To keep the subscription after that date it must be upgraded to pay-as-you-go. That removes the spending limit, so nothing in Azure stops spending at €500 any more (verify the exact upgrade behavior in the portal before upgrading).

The docs disagree with the real situation. [`11-security.md`](../architecture/11-security.md) and [`14-cost-estimate.md`](../architecture/14-cost-estimate.md) say the subscription is "Pay-As-You-Go from the start", but [ADR 0016](0016-sandbox-region-sweden-central.md) records a free trial.

The design already plans three cost rails: budget alerts in `_global/foundation`, the budget guard policy (Deny on named expensive SKUs, phase 2) and the leftover-resources alert in `_global/monitoring`. The open questions are when the budgets must exist, what they notify, and whether an alert alone is enough without a spending limit.

A subscription budget of €450 already exists, created by hand in the portal by the engineer, with actual-cost alerts at 25, 50, 75 and 100 % (€112.50, €225, €337.50, €450; the 100 % alert was added on 2026-12-25). It is not in Terraform, and the docs name different thresholds (50, 80 and 100 % in [`14-cost-estimate.md`](../architecture/14-cost-estimate.md)). Nothing warns about a forecast overrun.

Phases 1b and 2 deploy almost nothing that costs money (€0–10, [`14-cost-estimate.md`](../architecture/14-cost-estimate.md)). The first real spend is the hub and dev cluster in phase 3.

## Options

### A. Upgrade before the trial ends, with alerts only (budgets in phase 1b)

The existing manual budget protects the upgrade, so the upgrade does not wait for Terraform. The manual subscription budget stays in the portal until the upgrade; the engineer imports it into `_global/foundation` after upgrading (decided 2026-12-25). Until then, phase 1b creates only:

- one budget per environment (`hub`, `dev`, `prod`), filtered on the `env` tag, so cost per environment is visible (NFR-10).

Notifications go to contact emails on the budget itself, so foundation does not depend on `_global/monitoring`, which is applied after it. The action group in `_global/monitoring` is added as a second receiver once that stack exists. The phase 2 budget guard policy and the leftover alert stay as planned.

- For: budget alerts are free; simple; matches the existing design; nothing can delete resources by accident.
- Against: an alert does not stop spending. A cluster forgotten overnight costs about €31 a day ([`14-cost-estimate.md`](../architecture/14-cost-estimate.md)) until the engineer reacts.

### B. Option A plus an automatic kill switch

As A, and the 100 % alert also starts an automation (Logic App or Automation runbook) that deletes the session resources (everything outside the persistent allow-list).

- For: spending stops without a human.
- Against: a new identity with delete rights on every session resource group, a new component to build and test, and the risk of deleting the wrong thing. It is unusual for a sandbox, and a rehearsal could not be done without spending money.

### C. Let the trial end and start a new subscription for phase 3

- Against: the persistent layer (state account, `_global` stacks, Key Vaults with purge protection) is disabled with the trial, and the region check from ADR 0016 would have to be repeated. Rejected.

## Recommendation

**Option A.** The rails that are already designed (budget alerts, the deny policy from phase 2, the leftover alert, the `down` workflow that fails while resources are left) cover the realistic failure, a forgotten session, within a day. A kill switch adds a risky delete path to stop a loss of about €31 a day. Revisit B if a forgotten session actually happens; record it in `docs/cost/sessions.md`.

The contact email is not committed. It comes from an environment variable (`PLATFORM_BUDGET_EMAIL`) read in `_global/env.hcl`, like the subscription ID.

## Consequences (if A is accepted)

- The upgrade can go ahead whenever the engineer chooses before 2027-01-08; the manual budget already covers it. The engineer records the date in [`14-cost-estimate.md`](../architecture/14-cost-estimate.md).
- After the upgrade, the engineer imports the manual subscription budget into foundation instead of creating a second one, and adds a 100 % forecast alert so a projected overrun warns before it happens. This is a follow-up ticket for after the upgrade, not a phase 1b deliverable. The module's tests assert the five thresholds.
- `14-cost-estimate.md` changes "50/80/100 % of €450" to "25, 50, 75 and 100 % actual, 100 % forecast".
- `11-security.md` and `14-cost-estimate.md` drop "Pay-As-You-Go from the start" and state the trial, the upgrade date and this ADR.
- FR-09 "Phase 1: budget alert fires" is verified by a temporary low threshold budget, or by the 50 % forecast alert, and recorded in `docs/dr/results.md`.

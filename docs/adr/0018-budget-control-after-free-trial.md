# ADR 0018 — Budget control after the free trial

- **Status:** Proposed
- **Decided by:**
- **Applies to:** the sandbox subscription, `_global/foundation` (budgets), `_global/monitoring` (action group).
- **Requirement IDs:** CON-03 (€500 hard budget), FR-09 (cost visible; "Phase 1: budget alert fires"), NFR-10 (cost per environment).
- **Relates to:** [ADR 0016](0016-sandbox-region-sweden-central.md) (asks for this ADR), [ADR 0001](0001-base-and-enterprise-editions.md) guard 4, [14-cost-estimate.md](../architecture/14-cost-estimate.md).

## Decision

The sandbox is an Azure free trial whose credit ends about 2027-01-08. Upgrading to pay-as-you-go removes the spending limit, so nothing in Azure stops spending at €500 any more (verify the exact behavior in the portal before upgrading). The budget is then controlled by alerts only, with no automatic kill switch.

The engineer already created a €450 subscription budget by hand in the portal, with actual-cost alerts at 25, 50, 75 and 100 % (the 100 % alert was added on 2026-12-25). It protects the upgrade, so the upgrade does not wait for Terraform and can happen any time before 2027-01-08.

`_global/foundation` creates one budget per environment (`hub`, `dev`, `prod`), filtered on the `env` tag, so cost per environment is visible (NFR-10). Notifications go to the contact email on each budget, so foundation does not depend on `_global/monitoring`; the action group is added as a second receiver once that stack exists. The email comes from the environment variable `PLATFORM_BUDGET_EMAIL`, read in `_global/env.hcl`, and is never committed.

After the upgrade, the engineer imports the manual subscription budget into foundation, so it is not counted twice, and adds a 100 % forecast alert. This is not a phase 1b deliverable.

The other cost rails stay as designed: the budget guard policy (phase 2), the leftover-resources alert in `_global/monitoring`, and the `down` workflow that fails while resources are left. A forgotten session costs about €31 a day ([`14-cost-estimate.md`](../architecture/14-cost-estimate.md)), so these rails cover the realistic failure. Revisit a kill switch if a forgotten session actually happens, and record it in `docs/cost/sessions.md`.

## Consequences

- The engineer upgrades the subscription before 2027-01-08 and records the date in [`14-cost-estimate.md`](../architecture/14-cost-estimate.md).
- `14-cost-estimate.md` changes "50/80/100 % of €450" to "25, 50, 75 and 100 % actual, 100 % forecast". `11-security.md` and `14-cost-estimate.md` drop "Pay-As-You-Go from the start" and state the trial, the upgrade date and this ADR.
- After the upgrade, a follow-up ticket imports the manual budget into foundation. The module's tests assert the five thresholds.
- FR-09 "Phase 1: budget alert fires" is verified with a temporary low-threshold budget and recorded in `docs/dr/results.md`.

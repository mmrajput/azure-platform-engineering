# ADR 0002 — Prod approval gate for a solo engineer

- **Status:** Proposed
- **Applies to:** L3 (identity and access), L4 (prod apply/destroy workflows), [`11-security.md`](../architecture/11-security.md) (GitHub OIDC table), [`04-governance-enterprise-layer.md`](../architecture/04-governance-enterprise-layer.md) (GitHub Actions row)
- **Context in review:** [`architecture-review-2026-12.md`](../review/architecture-review-2026-12.md) finding `L3-03`

## Context

The design calls for the prod environment's apply and destroy workflows to be gated by a GitHub environment with **required reviewers**, so no change reaches prod without a second pair of eyes ([`04-governance-enterprise-layer.md`](../architecture/04-governance-enterprise-layer.md): "a separate apply workflow gated by a GitHub environment with required reviewers").

GitHub enforces this strictly: **the user who starts the deployment cannot approve their own run**, even if they are listed as a required reviewer. A solo engineer who is the only person on the repository therefore cannot pass their own prod gate. Without a decision, prod deployments are blocked.

This is not a security problem — a solo engineer has one pair of eyes and that is the real limit — but the design must state honestly how the gate works in this project. The 2026-11 critical review flagged it as finding `M.branch-protection` and the 2026-12 review as `L3-03`.

## Options

### Option A — Second GitHub account as the approver (recommended)

Create a second GitHub account (`<handle>-approver`) and add it as the sole required reviewer on the `apply-prod` and `destroy-prod` GitHub environments.

- **How it works:** the engineer opens and merges a PR under their main account, kicks off the apply workflow, then switches to the approver account in a second browser profile (or on the phone) and approves the run. Both accounts are owned by the engineer; the gate is a *speed bump*, not a two-person rule.
- **Account hardening:** the approver account has MFA, a separate recovery email, and no admin rights on the repository. It only sees the environment approval prompt. In Azure it holds no roles at all — the Azure write identity is still `mi-ci-prod`, which is triggered only by the approved workflow run.
- **Documented honestly** as a concession in `11-security.md`'s "Enterprise controls not built (accepted risks)" table and in the project README: "Solo engineer; the prod approval is a cooling-off step enforced by a second GitHub account the engineer also owns."
- **Cost:** €0. Two GitHub accounts on free plans. One more phone to carry MFA.
- **Enterprise path:** in a real team the approver becomes a group of engineers in a GitHub team, with `require review from code owners` on `terraform/live/prod/**`. Code change only: add a team, flip the required-reviewer setting from the single account to the team.

### Option B — Wait timer instead of required reviewers

Remove required reviewers from the prod environment; replace with a **15-minute wait timer** (GitHub environment protection rule). The engineer can trigger prod deployments, and they run after a fixed cool-off period that can be cancelled during the wait.

- **How it works:** engineer merges the PR, the apply workflow starts, GitHub holds the deployment for 15 minutes with a clearly visible countdown. During the countdown the engineer can cancel the workflow (stopping the apply), and any obvious mistake caught in the wait window costs nothing.
- **What it does not give:** a second identity. A deliberate, rushed, or unattended mistake still runs; there is no checkpoint "someone else looked at this".
- **Documented** as a fail-safe time window, not a two-person rule.
- **Cost:** €0. No second account.
- **Enterprise path:** add required reviewers on top of the wait timer when a team exists; the two settings compose.

### Option C — No approval gate; rely on the PR review and `block-prod.sh`

Remove both required reviewers and wait timer from the prod environment. Rely on the PR review on `main` and on `block-prod.sh` to stop mistakes against prod from Claude Code.

- **How it works:** merging to `main` triggers the prod apply directly. The design still protects against accidental Terraform runs on the engineer's laptop (`block-prod.sh` blocks `terraform/live/prod/**` paths) and against secrets being wrong (OIDC, environment-scoped).
- **What it does not give:** any pause between "I merged" and "it ran". A single click can push prod.
- **Documented** as a deliberate speed-over-safety trade-off for a demo project. Cannot be left in place at Enterprise.
- **Cost:** €0.
- **Enterprise path:** a redesign at the first real team member — required reviewers must come back on. This option is the least honest in an interview.

## Recommendation

**Option A** (second GitHub account as the sole approver).

The design doc claims "required reviewers on the prod environment"; option A is the only one that makes that claim literally true, by having a second identity whose approval is required. The honest concession — the engineer owns both accounts — is small to state, costs nothing, and matches how a small team would be bootstrapped anyway: one admin, one approver, grow from there. Options B and C make a weaker claim and need a rewrite of the gap table.

The clearest interview answer is: "No two-person rule, but every prod apply must be approved by a second identity; I own both to make the demo runnable alone. At the first team member the approver becomes a team, no code change."

## Consequences if accepted

- `11-security.md` GitHub OIDC table: `mi-ci-prod`'s `apply-prod` and `destroy-prod` subjects are gated by the GitHub environment which has `<handle>-approver` as required reviewer. Row added to "Enterprise controls not built (accepted risks)".
- `04-governance-enterprise-layer.md` GitHub Actions row: current wording "required reviewers" stays correct.
- Project README: one sentence under *Status* stating the approver is a second account the engineer owns.
- `.github/CODEOWNERS`: add `<handle>-approver` as a code owner for `terraform/live/prod/**` so the same approval story applies to PR review.
- No Terraform change.

## Decided by

<!-- engineer fills in -->

# ADR 0019 — State container and plan access for the `_global` stacks

- **Status:** Proposed
- **Decided by:**
- **Drafted by:** Claude, 2026-12-24 (phase 1b planning)
- **Applies to:** `terraform/bootstrap/` (state containers), `terraform/live/_global/env.hcl`, the `terraform` CI workflow.
- **Requirement IDs:** CR-02 (A.5.15 access control, A.8.9 configuration management), OR-03 (change management), CON-04 (one engineer).
- **Relates to:** [02-subscription-model.md](../architecture/02-subscription-model.md), [05-iac-terragrunt.md](../architecture/05-iac-terragrunt.md), [11-security.md](../architecture/11-security.md) (OIDC identity table), `.claude/rules/governance.md`.

## Context

Two gaps block the first `_global` stack.

1. **No state container for `_global`.** `terraform/bootstrap` creates `tfstate-hub`, `tfstate-dev` and `tfstate-prod`. No document names the container for `_global/foundation`, `governance` and `monitoring`. Their state holds every role assignment and federated credential in the platform, so whoever can write it can change who may deploy.
2. **No identity for CI plans.** [`05-iac-terragrunt.md`](../architecture/05-iac-terragrunt.md) and `.claude/rules/governance.md` say "CI plans them with a read-only identity", but the OIDC identity table in [`11-security.md`](../architecture/11-security.md) has no such identity. A `_global` plan reads objects at subscription and management-group scope (budgets, policy assignments, management groups) and in Entra ID (groups, applications). The same governance rules say no OIDC identity gets a role at subscription scope, and `sp-claude-reader` is limited to resource groups. As written, no identity can plan `_global` in CI.

The engineer also decided on 2026-12-24 that no new CI checks are added before phase 4 closes.

## Options

### A. New `tfstate-global` container and a read-only CI identity at subscription scope

Add `tfstate-global` (engineer: Storage Blob Data Contributor; `mi-ci-global-plan`: Storage Blob Data Reader). Create `mi-ci-global-plan` with Reader at subscription scope, Microsoft Graph read permissions, and a federated credential for `environment:plan-global`.

- For: every `_global` PR shows a real plan in CI.
- Against: breaks the "no subscription scope" rule (read-only, but it can list everything); needs Graph app roles that the engineer grants in Entra; a new CI job, against the 2026-12-24 decision.

### B. New `tfstate-global` container, no CI plan for `_global` in Base Edition

Add `tfstate-global` with data access for the engineer only. CI runs everything that needs no Azure for `_global`: format, validate, TFLint, Checkov, `terraform test` on the modules, and Conftest on the test plans. The engineer runs `terragrunt plan` locally and pastes the summary (resource counts and any replace or destroy) into the PR description.

- For: no new identity, no exception to the scope rule, no new CI job; the state that holds the platform's access rights is writable by one person only.
- Against: the plan in the PR is self-reported, not produced by CI. This is acceptable with one engineer (CON-04), who also applies.

### C. Keep `_global` state in `tfstate-hub`

The Enterprise Edition layout keeps `_global` and hub state in sub-hub, so this looks consistent.

- Against: `mi-ci-hub` holds write access to `tfstate-hub` for its apply jobs. A compromised hub pipeline could then rewrite the state of the role assignments. Rejected.

## Recommendation

**Option B** for Base Edition, and **Option A** as the Enterprise Edition target (Reader at sub-hub scope only, which is no longer the whole platform). B closes the state gap now and adds nothing that runs in CI before phase 4. When CI hardening is done after phase 4, A is the item to add.

## Consequences (if B is accepted)

- `terraform/bootstrap` adds `tfstate-global` with the engineer's role assignment. The engineer applies it, together with container soft delete (AB#57), in one run.
- `_global/env.hcl` sets `state_container = "tfstate-global"` and reads `ARM_STATE_ACCOUNT_GLOBAL` and `ARM_SUBSCRIPTION_ID_GLOBAL`.
- `05-iac-terragrunt.md`, `02-subscription-model.md` and `.claude/rules/governance.md` change "CI plans them with a read-only identity" to "the engineer plans them locally; CI runs static checks and module tests". `11-security.md` adds `mi-ci-global-plan` to the list for after phase 4.
- The PR template gets a "Local plan summary" section for PRs that touch `terraform/live/_global/`.

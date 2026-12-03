# Review progress

The work in [`architecture-review-2026-12.md`](architecture-review-2026-12.md) is too long for one session, so this file keeps the state in the repository. **Read this file first when starting a session or continuing the review.** Do not redo finished layers.

## Current state

- **Branch:** `docs/review-l1-l4`
- **Current step:** L3 complete. Next: Layer L4 (IaC & state: Terragrunt structure, state backends, module versioning, pipeline identities, drift detection). **Last layer before PR 1 opens.**
- **Layers done:** Step 0 (commit `fa05230`); L1 (commit `df817a4`); L2 (commit `1179996`); L3 (commit TBD — add hash after this commit).
- **PR status:** PR 1 (`docs/review-l1-l4`) covers Step 0 plus L1–L4; not yet opened.

## ADRs drafted

- **ADR 0001 — Enterprise modules in the repository.** Accepted 2026-12-03. No action for the engineer; docs 01, 05, 20 already match. Docs 06 (guards table), 07 (how Enterprise modules are tested), 19 (where module authoring fits the delivery plan) are flagged for L4, L4 and L12.

## Carried forward to later layers

- **Doc 06 guards table:** write in L4 or L6, four rows per ADR 0001.
- **`check-units.sh`:** note in L4 that it must fail on a Demo list naming an Enterprise stack (guard 2 from ADR 0001).
- **Conftest `policy/profile.rego`:** note in L4 that this rule must fail any Demo plan with `tags.profile == "enterprise"` (guard 3).
- **Doc 07:** update to describe Enterprise module tests (same shape as Demo, `command = plan`, mock provider).
- **Doc 19:** add a line saying Enterprise modules are authored alongside Demo modules in each phase but never deployed.
- **`scripts/smoke/wait-for-policy.sh`:** write in phase 2 (not this session); referenced by doc 04 and `bootstrap.md`.

## Plan

Three PRs, each small enough to review properly:

- **PR 1 — `docs/review-l1-l4`:** Step 0 plus L1–L4. Opened after L4; waits for the engineer's review before PR 2 starts.
- **PR 2 — `docs/review-l5-l8`:** L5–L8, branched from `main` after PR 1 merges.
- **PR 3 — `docs/review-l9-l12`:** L9–L12, including the scope ADR.

## Working rules

- Finish one layer before starting the next. Each layer is one commit (`docs(L2): …`).
- Update this file at the end of every layer and before every pause. Commit it with the layer.
- If context is getting full, finish the current layer, update this file, commit, and tell the engineer to start a fresh session. Never leave a layer half done.

## Open questions for the engineer

None from L1.

## ADRs waiting for a decision

1. **[ADR 0002 — Prod approval gate for a solo engineer](../adr/0002-solo-engineer-prod-approval.md)** (Proposed, from L3). Recommended option A: a second GitHub account the engineer also owns, declared as a concession. Options B (wait timer) and C (no gate) also described. Low blast radius — no code change, only repository-settings and the OIDC table row.

ADR 0001 is Accepted (per the engineer's 2026-12-03 decision in the prompt). The scope ADR drafted in L12 is the most important and must be decided before the delivery plan changes.

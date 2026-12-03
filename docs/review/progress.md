# Review progress

The work in [`architecture-review-2026-12.md`](architecture-review-2026-12.md) is too long for one session, so this file keeps the state in the repository. **Read this file first when starting a session or continuing the review.** Do not redo finished layers.

## Current state

- **Branch:** `docs/review-l1-l4`
- **Current step:** L4 complete. Next: open PR 1 (`docs/review-l1-l4`), then start a fresh branch `docs/review-l5-l8` from `main` after PR 1 merges.
- **Layers done:** Step 0 (commit `fa05230`); L1 (commit `df817a4`); L2 (commit `1179996`); L3 (commit `c9d9629`); L4 (commit TBD — add hash after this commit).
- **PR status:** PR 1 (`docs/review-l1-l4`) covers Step 0 plus L1–L4; ready to open after this commit.

## ADRs drafted

- **ADR 0001 — Enterprise modules in the repository.** Accepted 2026-12-03. Doc 06 guards table, doc 07 Enterprise module tests, doc 19 Enterprise-authored-alongside-Demo line all landed in L4.
- **ADR 0002 — Prod approval gate for a solo engineer.** Proposed; recommended option A (second GitHub account). Low blast radius.
- **ADR 0003 — Demo Key Vault lifecycle.** Proposed; stable name, purge protection off, `az keyvault purge` at teardown for Demo; purge protection stays on for Enterprise through the profile.

## Carried forward to later layers

- **`scripts/smoke/wait-for-policy.sh`:** write in phase 2 (not this session); referenced by doc 04 and `bootstrap.md`.
- **`policy/keyvault.rego`:** write in phase 2 along with the other Conftest rules; asserts Demo ⇒ purge protection off, Enterprise ⇒ on, per ADR 0003.
- **`policy/profile.rego` and the Azure Policy Deny on `profile = enterprise`:** write in phase 2 (both are called out in the delivery plan now).
- **`up.sh` pre-apply `az keyvault purge` and `down.sh` post-destroy `az keyvault purge`:** write in phase 3 (when `02-shared` is first built), per ADR 0003.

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

None from L1–L4 beyond the ADR decisions below.

## ADRs waiting for a decision

1. **[ADR 0002 — Prod approval gate for a solo engineer](../adr/0002-solo-engineer-prod-approval.md)** (Proposed, from L3). Recommended option A: a second GitHub account the engineer also owns, declared as a concession. Options B (wait timer) and C (no gate) also described. Low blast radius — no code change, only repository-settings and the OIDC table row.
2. **[ADR 0003 — Demo Key Vault lifecycle](../adr/0003-demo-key-vault-lifecycle.md)** (Proposed, from L4). Recommended option B: stable name per environment, `purge_protection_enabled = false`, seven-day soft delete for Demo; `az keyvault purge` at teardown; purge protection stays on for Enterprise through the profile. Option A (per-build suffix, the current docs) and option C (stable name + purge protection on, accept soft-deleted accumulation) also described. Low blast radius — docs-only in this layer; the module changes land in phase 2 (Conftest rule) and phase 3 (the module inputs and `up.sh`/`down.sh` purge calls).

ADR 0001 is Accepted (per the engineer's 2026-12-03 decision in the prompt). The scope ADR drafted in L12 is the most important and must be decided before the delivery plan changes.

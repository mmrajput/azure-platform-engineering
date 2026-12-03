# Review progress

The work in [`architecture-review-2026-12.md`](architecture-review-2026-12.md) is too long for one session, so this file keeps the state in the repository. **Read this file first when starting a session or continuing the review.** Do not redo finished layers.

## Current state

- **Branch:** `docs/review-l1-l4`
- **Current step:** Step 0 complete. Next: Layer L1 (Tenancy, management groups, subscriptions, landing zone, policy baseline).
- **Layers done:** Step 0 — commit TBD (replace with hash after commit).
- **PR status:** PR 1 (`docs/review-l1-l4`) covers Step 0 plus L1–L4; not yet opened.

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

None yet (Step 0 was mechanical).

## ADRs waiting for a decision

None yet. The scope ADR drafted in L12 is the most important and must be decided before the delivery plan changes.

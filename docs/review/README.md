# Architecture reviews

Reviews describe findings against the design in [`docs/architecture/`](../architecture/) and the decisions in [`docs/adr/`](../adr/). Findings fix the docs or become a Proposed ADR; the review files themselves are a record of what was found and how it was resolved, kept so nothing gets lost between sessions.

| Review | Date | Scope | Status |
| --- | --- | --- | --- |
| [`2026-11-critical-review.md`](2026-11-critical-review.md) | 2026-11 | Full architecture, early critical read | Open (resolved layer by layer in the 2026-12 review) |
| [`architecture-review-2026-12.md`](architecture-review-2026-12.md) | 2026-12 | Layer-by-layer resolution (L1–L12) | In progress — see [`progress.md`](progress.md) |
| [`2026-12-azure-sa-triage.md`](2026-12-azure-sa-triage.md) | 2026-12-08 | Triage of 42 SA findings (SA-01–SA-42) against the two-Edition model (ADR 0001) | Active — replaces the original SA review as the working source for resolving findings |

Related:

- [`progress.md`](progress.md) — current layer, next step, open questions. Read this before continuing any review work.
- Findings fix docs in place where possible. Where a fix changes the design, a Proposed ADR is drafted in [`docs/adr/`](../adr/) and the architecture doc links to it.

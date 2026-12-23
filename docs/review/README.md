# Architecture reviews

Reviews describe findings against the design in [`docs/architecture/`](../architecture/) and the decisions in [`docs/adr/`](../adr/). Findings fix the docs in place or become a Proposed ADR; the review files are the permanent record.

| Review | Date | Scope | Status |
| --- | --- | --- | --- |
| [`2026-12-azure-sa-triage.md`](2026-12-azure-sa-triage.md) | 2026-12 | 42 SA findings (SA-01–SA-42) triaged against the two-Edition model (ADR 0001) | Complete — all findings resolved; SA-02 spike deferred to phase 1 |
| [`2026-12-phase-1a-step-back.md`](2026-12-phase-1a-step-back.md) | 2026-12-22 | Threat model checked against what phase 1a built, plus open items | Complete — F2 open, PAT scope to verify (F4, F5) |

The earlier layer-by-layer review (2026-11 through 2026-12, L1–L12) is closed. Its findings and ADRs 0001–0011 are in [`docs/adr/`](../adr/); the git history holds the detail.

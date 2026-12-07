# ADR 0012 implementation progress

## Done

### Root group (commit: docs(editions): CLAUDE.md and README files)
- `CLAUDE.md` — rules 2 and 3 rewritten; rule 7 (ADR discipline) added
- `README.md` — status table, cost paragraph updated
- `docs/architecture/README.md` — status table, intro/cost paragraph updated; enterprise-rollout.md link updated to enterprise-components.md; "Enterprise and extensions" section updated; phase table updated

### Architecture group (commit: docs(editions): architecture files)
- All 22 files in the Architecture section of `0012-impact-map.md` completed
- `enterprise-rollout.md` renamed to `enterprise-components.md` and rewritten as per-component playbook
- `bootstrap.md` updated for per-env state containers and ARM_SUBSCRIPTION_ID_* variables
- All Demo/Enterprise/profile terminology replaced throughout

### ADR group (commit: docs(adr): align ADRs 0001–0011 with the editions model)
- Renamed `0001-enterprise-modules-in-repo.md` → `0001-base-and-enterprise-editions.md`; rewrote in full from ADR 0012 content
- ADRs 0002–0011: added `Revised 2026-12-07.` and terminology notes per impact map
- ADRs 0004, 0005, 0009: `Revised 2026-12-07.` only (no edition terminology found)

## Next

### Last file group (commit: docs(adr): fold ADR 0012 into ADR 0001 and remove working files)
- Verify register lives in enterprise-components.md and ADR 0001 holds ADR 0012 content
- Update any remaining links pointing to 0012 files
- `git rm` the four 0012 working files

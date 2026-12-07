# ADR 0012 implementation progress

## Done

### Root group (commit: docs(editions): CLAUDE.md and README files)
- `CLAUDE.md` — rules 2 and 3 rewritten; rule 7 (ADR discipline) added
- `README.md` — status table, cost paragraph updated
- `docs/architecture/README.md` — status table, intro/cost paragraph updated; enterprise-rollout.md link updated to enterprise-components.md; "Enterprise and extensions" section updated; phase table updated

## Next

### Architecture group
Work through each file in the Architecture section of `0012-impact-map.md` in order. One commit for the whole group: `docs(editions): architecture files`.

Files to do (in order):
1. `docs/architecture/01-overview.md` — rewrite opening model, add Edition+Upgrade-setting columns to component catalog
2. `docs/architecture/02-subscription-model.md` — rewrite for Base/Enterprise Edition side-by-side
3. `docs/architecture/03-networking.md` — edition column in scope tables, rewrite outbound and inbound sections
4. `docs/architecture/04-governance-enterprise-layer.md` — rewrite policy table (delete profile=enterprise Deny, add budget guard)
5. `docs/architecture/05-iac-terragrunt.md` — rewrite repo layout and root configuration sections
6. `docs/architecture/06-deployment-control.md` — rewrite deployment list, delete sizing table, rewrite guards table
7. `docs/architecture/07-testing.md` — rewrite module tests section, delete Enterprise-module line, replace Rego examples
8. `docs/architecture/08-deployment-workflow.md` — rename label edition=var.edition, replace switch example
9. `docs/architecture/09-delivery-workflow.md` — no change
10. `docs/architecture/10-workload-contract.md` — replace "(Enterprise)" with "(Enterprise Edition component)"
11. `docs/architecture/11-security.md` — rewrite posture tables; terminology edits
12. `docs/architecture/12-observability.md` — edition terminology edits
13. `docs/architecture/13-storage-backup-dr.md` — add edition columns, rewrite PostgreSQL table, DR and blob sections
14. `docs/architecture/14-cost-estimate.md` — restructure: Base Edition section + per-Enterprise-Edition-component add-on cost list
15. `docs/architecture/15-data-platform.md` — terminology edit
16. `docs/architecture/16-automated-remediation.md` — terminology edit
17. `docs/architecture/17-roadmap-extensions.md` — edition terminology edits in table
18. `docs/architecture/19-portfolio-delivery-plan.md` — rewrite phase 2 governance row; remove "Enterprise modules authored alongside"
19. `docs/architecture/bootstrap.md` — update wait-for-policy.sh description; add per-env container convention
20. `docs/architecture/enterprise-rollout.md` → **rename to `enterprise-components.md`** + full rewrite as per-component playbook (including the verified register from `0012-register.md`)
21. `docs/architecture/20-kickoff-prompt.md` — terminology scan
22. `docs/architecture/21-developer-experience.md` — terminology scan

### ADR group (commit: docs(adr): align ADRs 0001–0011 with the editions model)
- Rename `0001-enterprise-modules-in-repo.md` → `0001-base-and-enterprise-editions.md`; rewrite in full from ADR 0012 content
- ADRs 0002–0011: add `Revised 2026-12-07.` and terminology notes per impact map

### Last file group (commit: docs(adr): fold ADR 0012 into ADR 0001 and remove working files)
- Verify register lives in enterprise-components.md and ADR 0001 holds ADR 0012 content
- Update any remaining links pointing to 0012 files
- `git rm` the four 0012 working files

# Simplification plan

Branch: `docs/simplify-plan`  
Baseline: `docs/review/simplification/baseline.json`  
Check script: `scripts/docs/check_docs.py`

---

## Decisions needed from the engineer

Answer these before the G-sessions start. Record your decision in this file under each item.

### D-1 — Rename `19-portfolio-delivery-plan.md` → `19-delivery-plan.md`

11 inbound links across 7 files:

| File | Link text / context |
| --- | --- |
| `README.md` (×2) | Link text "19-portfolio-delivery-plan.md" (line 5) and "Delivery plan" (line 42) |
| `docs/architecture/README.md` (×3) | "19 — Delivery Plan" (line 5), "Delivery Plan" (line 7), table row (line 74) |
| `docs/architecture/bootstrap.md` | "Portfolio Delivery Plan" (line 49) |
| `docs/architecture/20-kickoff-prompt.md` | "19-portfolio-delivery-plan.md" (line 20) |
| `docs/architecture/21-developer-experience.md` | "Portfolio Delivery Plan" (line 25) |
| `docs/adr/0001-base-and-enterprise-editions.md` | bare filename reference (line 136) |
| `docs/adr/0010-delivery-scope.md` (×2) | linked filename (lines 5, 48) |
| `docs/adr/0012-nextjs-storefront.md` | bare filename reference (line 159) |

**Decision:** ✅ Rename — decided 2026-12-08.

G1 (ADRs 0001, 0010, 0012) and G6 (doc 19 itself, plus 20-kickoff-prompt.md) update all inbound links in the same commit as the file they are editing.

---

### D-2 — Doc 19's portfolio material

Doc 19 contains two items that are portfolio/career language outside the README:

**Item A — Line 24:**
> Every release gets a changelog (release-please), a walkthrough in `docs/walkthrough/`, and a **LinkedIn post** with one screenshot or diagram.

The changelog and walkthrough are legitimate release documentation; the LinkedIn post is not.

**Item B — "Make it skimmable" section (lines 27–41):**
> The repository front page answers three questions within two minutes: what is it, does it work, how do you think.

Followed by a table with: README top, Platform walkthrough, Decision records, Walkthroughs, Postmortem, Workflow proof, Cost page.

The substance (walkthrough per phase, postmortem, cost page) is legitimate release documentation for stakeholders. The framing ("within two minutes", "how do you think") and the Workflow proof row ("screenshots of the Azure DevOps board… AI-assisted, human-decided") are written for a recruiter audience.

**Options:**
- **A — Keep in doc 19, rewrite as release documentation:** remove LinkedIn, reframe "Make it skimmable" as "Release documentation" (each phase ships a walkthrough, a postmortem, and a cost entry). Loses only the recruiter framing.
- **B — Move to README "About this project":** "Make it skimmable" and the LinkedIn bullet move there. Doc 19 is stripped to the phase table.
- **C — Remove from repo:** doc 19 becomes phase table only. Walkthrough/postmortem guidance lives only in CLAUDE.md or ADRs.

**Decision:** ✅ A — keep in doc 19, rewrite as release documentation. Remove LinkedIn. Reframe "Make it skimmable" as release documentation guidelines (walkthrough per phase, postmortem, cost entry). Strip recruiter framing ("within two minutes", "how do you think", "Workflow proof" row). Decided 2026-12-08.

---

### D-3 — English variant and header block

**English variant:**

| Form | Count (in-scope files, excluding triage) |
| --- | --- |
| licence (British) | 11 |
| license (American) | 0 |
| datacenter (American) | 7 |
| data centre (British) | 4 |
| organisation (British) | 2 |
| organization (American) | 0 |

The corpus is predominantly British (`licence` appears 11 times, `license` never). `datacenter` (7 hits) and `data centre` (4 hits) are mixed; the British form is "data centre". Recommendation: **British English throughout** — licence, data centre, organisation. G-sessions normalise on each edit.

**Decision:** ✅ British English — licence, data centre, organisation, normalise. Decided 2026-12-08.

**Header block:**

Proposed — a single italic line immediately after the `# Title`:

```
*Owner: Platform team · Status: [planned | in progress | built | verified] · ADRs: 0001, … · Requirements: FR-xx, NFR-xx, CR-xx*
```

This line is added by each G-session to the files it edits; G7 adds it to README.md and docs/architecture/README.md if applicable.

Status values: `planned` (phase not started), `in progress` (phase open), `built` (phase complete, not tested end-to-end), `verified` (smoke tests or equivalent evidence exists).

**Decision:** ✅ Accept proposed format. Decided 2026-12-08.

---

## Pre-existing broken links (fix in the same commit as the file edit)

| File | Broken link | Cause | Fix |
| --- | --- | --- | --- |
| `docs/architecture/11-security.md` | `../../scripts/bootstrap/secrets.yaml` | File is a phase 1b deliverable, does not exist yet | Replace with prose: "…inventoried in `scripts/bootstrap/secrets.yaml` (created in phase 1b)" |
| `docs/architecture/21-developer-experience.md` | `10-workload-contract.md#saleor-specifically` | Heading `## Saleor specifically` does not exist in doc 10; the section was renamed or removed | Update to `10-workload-contract.md` (file-level link) or the correct heading anchor |

---

## Tone hits per file

All 15 hits from `check_docs.py tone`. Most are `[portfolio]` matches on the filename `19-portfolio-delivery-plan.md` — they disappear automatically if D-1 is accepted (rename). Items that require a wording change regardless are marked **fix needed**.

| File | Line | Label | Action |
| --- | --- | --- | --- |
| `README.md` | 5 | portfolio | Filename reference — fixed by D-1 rename |
| `README.md` | 39 | portfolio | Filename reference — fixed by D-1 rename |
| `docs/architecture/19-portfolio-delivery-plan.md` | 24 | LinkedIn | **Fix needed** — handled by D-2 decision |
| `docs/architecture/20-kickoff-prompt.md` | 20 | portfolio | Filename reference — fixed by D-1 rename |
| `docs/architecture/21-developer-experience.md` | 25 | portfolio | Link text "Portfolio Delivery Plan" — rename link text to "Delivery Plan" |
| `docs/architecture/README.md` | 5 | portfolio | Filename reference — fixed by D-1 rename |
| `docs/architecture/README.md` | 7 | portfolio | Filename reference — fixed by D-1 rename |
| `docs/architecture/README.md` | 27 | Stage 2 | **Fix needed** — "yardstick for every Stage 2 decision" → "yardstick for every design decision" |
| `docs/architecture/README.md` | 74 | portfolio | Filename in table — fixed by D-1 rename |
| `docs/architecture/bootstrap.md` | 49 | portfolio | Link text "Portfolio Delivery Plan" → "Delivery Plan" |
| `docs/adr/0001-base-and-enterprise-editions.md` | 33 | old model | **Fix needed** — "sent the old model into a global switch" → "without this rule, a single global switch would control every environment" |
| `docs/adr/0001-base-and-enterprise-editions.md` | 136 | portfolio | Filename reference — fixed by D-1 rename |
| `docs/adr/0010-delivery-scope.md` | 5 | portfolio | Filename reference — fixed by D-1 rename |
| `docs/adr/0010-delivery-scope.md` | 48 | portfolio | Filename reference — fixed by D-1 rename |
| `docs/adr/0012-nextjs-storefront.md` | 159 | portfolio | Filename reference — fixed by D-1 rename |

---

## Per-file plan

Word counts from `wc -w`. Target words are estimates; a cut that loses a fact is wrong regardless of the number.

### `README.md` — 495 words → target ~400

**Purpose:** Entry point. What the platform is, its status, repository layout, where to start.

**Canonical:** Status table (Base/Enterprise edition breakdown), hourly cost (€1.27 / €1.62), repository layout tree.

**Duplications:** Cost figure repeated in `14-cost-estimate.md` — keep the one-line figure here, link for detail.

**Cuts:** First paragraph packs too many facts into one sentence; split into two. "About this project" section is correctly scoped for portfolio context — keep but trim the word count.

**Tone:** "About this project" is exempt. Outside it: none once D-1 rename is applied.

---

### `CLAUDE.md` — 618 words → target ~550

**Purpose:** Standing rules for every Claude Code session.

**Canonical:** Stack list, ownership rule, secrets rule, branch format, pre-PR checklist, standing rules 1–7.

**Cuts:** Standing rules can tighten by one sentence each without losing substance. Some rule bodies summarise content already in the linked doc; trim the body to one sentence + link.

**Tone:** Clean after D-1 rename.

---

### `docs/review/README.md` — 104 words → target ~80

**Purpose:** Index of review records.

**Cuts:** The paragraph about the earlier review can be one sentence. No other material.

---

### `docs/architecture/README.md` — 1,685 words → target ~1,400

**Purpose:** Navigation index — file list, phase table, reading guide, component catalog, Cilium and Redis notes.

**Duplications:** Component catalog overlaps with `01-overview.md` — the component catalog in the README is a navigation aid; keep but verify it matches doc 01's table.

**Cuts:** "Keeping this folder useful" section (lines 97–103) is meta-commentary about the folder itself — remove. Phase table prose can tighten; each phase's "read these" column is already a list. Remove "Stage 2" from the requirements row (D-3 tone fix).

**Tone:** "Stage 2" (line 27, see tone table) — fix.

---

### `docs/architecture/bootstrap.md` — 1,347 words → target ~1,100

**Purpose:** One-time bootstrap order: what to run before Terraform can run.

**Duplications:** State account details also in `02-subscription-model.md`; persistent stacks also in `05-iac-terragrunt.md`. This file owns the **order** only — replace cross-cutting explanations with links.

**Cuts:** Recovery scenario prose can be a numbered list. Policy propagation delay note (5–30 minutes) is owned here; keep. Remove "Steps B4–B8 are the first Terraform applied in this project" — that is a history note. Fix "Portfolio Delivery Plan" link text.

---

### `enterprise-components.md` — 5,699 words → target ~5,000

**Purpose:** Per-component Enterprise Edition playbook, creation-time register, state playbook.

**Canonical:** All 15 component entries with seam variables, plug-in effects, costs, seam tests. Creation-time register (sole location). Cross-subscription RBAC table.

**Cuts:** Introduction (how every component is added) can be condensed from ~150 words to ~60. Each component entry follows a pattern — verify no entry has paragraphs that restate another component or the ADR. The state playbook (~300 words) is clean; keep.

**Tone:** Clean.

---

### `00-requirements.md` — 3,668 words → target ~3,200

**Purpose:** Requirement traceability yardstick.

**Canonical:** All FR, NFR, CR, OR, CON IDs; "Met by" and "Verified by" columns; stakeholder table; assumptions A-01–A-18.

**Cuts:** Purpose and scope section (~150 words) can tighten; the out-of-scope list has items that are single-word bullets — keep the structure, tighten the prose. "Gaps" section is a table — no prose to cut.

**Tone:** Clean.

---

### `01-overview.md` — 1,592 words → target ~1,350

**Purpose:** Architecture overview: component catalog, edition model, Cilium and Redis notes.

**Canonical:** Component catalog table (25 rows, edition labels, upgrade settings). Cilium limitations. Redis note.

**Duplications:** Component catalog partially repeated in `docs/architecture/README.md` — keep both (different purpose: overview vs navigation) but verify they are consistent.

**Cuts:** "Capacity bands and design ceiling" section (~400 words, added in SA-22–SA-28) is accurate but wordy; tighten each band to one row in a table.

**Tone:** Clean.

---

### `02-subscription-model.md` — 515 words → target ~430

**Purpose:** Subscription and state layout; compensating controls.

**Canonical:** Subscription model table, variables pattern, compensating controls table, explicit gap.

**Cuts:** Intro paragraph restates ADR 0001; replace with one sentence + link. The compensating controls table is well-structured; keep.

---

### `03-networking.md` — 3,267 words → target ~2,800

**Purpose:** Hub-and-spoke topology, CIDRs, subnets, DNS, NSGs, module interface.

**Canonical:** Address space allocation table, subnet design tables (all CIDRs), peering settings, NSG rules, module interface variable names, design decisions table.

**Cuts:** Outbound egress section explains NAT Gateway vs Azure Firewall narrative twice (prose then table) — keep the table, shorten the prose. Private endpoint section prose can be condensed; the placement table is canonical.

---

### `04-governance-enterprise-layer.md` — 1,793 words → target ~1,500

**Purpose:** Management group hierarchy, Azure Policy assignments, PIM, AKS day-two.

**Canonical:** Management group diagram, policy assignments table, state account exemption, 5–30 minute propagation delay, must-have/should-have components.

**Cuts:** "Must-have" and "should-have" section is a checklist written as prose; convert remaining prose to bullets. PIM and GitHub OIDC sections each have a paragraph restating what is in `11-security.md` — replace with one sentence + link.

---

### `05-iac-terragrunt.md` — 2,125 words → target ~1,700

**Purpose:** Why Terragrunt, persistent layer, repository layout, root.hcl, env.hcl structure.

**Canonical:** Terragrunt problems/solutions table, persistent layer table, repository layout tree, root.hcl example.

**Cuts:** "What Terragrunt solves" section narrative (~200 words) precedes the table and mostly duplicates it — cut to one sentence. The env.hcl example (20 lines of HCL) is canonical; keep.

---

### `06-deployment-control.md` — 2,052 words → target ~1,700

**Purpose:** Three-layer control model, stack list, guards, apply rules, safety rules.

**Canonical:** Guards table (sole location for the four guards), apply rules per environment, spot capacity table, checks run by `check-units.sh`.

**Cuts:** Opening narrative (~150 words) explains the three-layer model before the table — merge into the table's introduction. Safety rules prose can tighten to a list.

---

### `07-testing.md` — 2,627 words → target ~2,100

**Purpose:** Test levels, module unit tests, Conftest policy tests, integration, smoke, drift, load.

**Canonical:** Test levels table, seam test list (`reserved_subnets_exist`, `seam_firewall.tftest.hcl`, etc.), two-configuration testdata fixture requirement (SA-42), `noncompliant_plan.json` assertions.

**Cuts:** Module test example HCL is canonical; keep. The narrative explaining why each level exists (prose before each table) can be tightened to one sentence per level. `check-units.sh` section repeats from `06-deployment-control.md` — keep the list of checks, remove the duplicate explanation.

---

### `08-deployment-workflow.md` — 3,441 words → target ~2,800

**Purpose:** Terragrunt → Azure and ArgoCD → Kubernetes; cluster-secret bridge; app of apps.

**Canonical:** Ownership table, cluster-secret bridge annotations and labels, private API DNS ordering constraint, app of apps structure.

**Cuts:** Deployment flowchart prose (~200 words) narrates the diagram — trim to one sentence intro. ArgoCD app-of-apps section explains the GitOps pattern before describing the structure; pattern explanation is in ADR 0004 — replace with link. The "hub-down sessions" paragraph at the end is a note about operational behaviour; keep but tighten.

---

### `09-delivery-workflow.md` — 705 words → target ~580

**Purpose:** Azure DevOps Boards, MCP scope, end-to-end change loop.

**Canonical:** Workflow flowchart, MCP PAT scope, guardrails list.

**Cuts:** Opening paragraph restates the boards-only scope and then the table says the same thing. Keep the table, reduce the prose.

---

### `10-workload-contract.md` — 1,500 words → target ~1,250

**Purpose:** What an application must provide; Saleor specifics; data services.

**Canonical:** Workload contract table (OCI image through PreSync hook), Django-behind-AGC settings, data services table, APQ requirement for Front Door caching.

**Cuts:** "Saleor specifically" section heading is not an anchor (broken from doc 21 — see pre-existing broken links). Rename or add an explicit anchor. Redis non-persistence warning: keep. Intro narrative can tighten.

**Tone:** Fix anchor for doc 21 reference.

---

### `11-security.md` — 5,008 words → target ~4,200

**Purpose:** Defence-in-depth model, licence plan, attack paths, OIDC table, secrets catalogue, posture table.

**Canonical:** Entra P2 licence plan table (US pricing, fallback test decision), GitHub OIDC federated credentials table (7 identities), attack paths diagram, posture table.

**Cuts:** Security layers introduction (~250 words) narrates the model before each layer's table — trim to one sentence per layer. Kubernetes 4C model section has narrative that precedes each sub-section and re-explains the model — cut the narrative, keep the tables. Fix pre-existing broken link to `secrets.yaml`.

---

### `12-observability.md` — 3,139 words → target ~2,600

**Purpose:** Signal routing, log plans, what survives teardown, alerting, Azure Managed Grafana.

**Canonical:** Signal routing table, log plans (Basic vs Auxiliary), teardown survival table, alerting split (Alertmanager vs Azure Monitor).

**Cuts:** Introduction (~200 words) explains why Azure-native and self-hosted stacks coexist — keep the table, reduce the prose to one paragraph. Each alerting section has a narrative preceding the list; trim narrative.

---

### `13-storage-backup-dr.md` — 5,188 words → target ~4,300

**Purpose:** Data inventory, recovery targets, protection per store, DR patterns, restore test.

**Canonical:** Data inventory tiers table, recovery targets table, PostgreSQL and Blob protection tables, Azure Backup configuration, DR cost estimates, restore test session procedure.

**Cuts:** "Region decision" section (~250 words) is now decided (ADR 0013 — West Europe primary + North Europe DR); replace narrative with one sentence + link to ADR 0013. DR patterns section (backup/restore, pilot light, warm standby, active-active) has ~300 words of narrative per pattern — keep the pattern summary table, trim the prose.

---

### `14-cost-estimate.md` — 3,222 words → target ~2,700

**Purpose:** Cost per hour and session, breakdown table, scenarios, FinOps, Enterprise add-ons.

**Canonical:** Assumptions (prices from Azure Pricing Calculator 26 Nov 2026, West Europe EUR), €1.27/hour (€1.62 with Bastion + Defender), 24/7 breakdown table, scenarios table, Enterprise Edition add-on costs table.

**Cuts:** FinOps section (~400 words) is well-structured; trim the narrative that precedes each FinOps tool — keep the tool name and what it does, cut the "why this matters" sentences (they're generic advice).

---

### `15-data-platform.md` — 2,438 words → target ~1,900

**Purpose:** Enterprise Edition data platform: Fabric mirroring, OneLake, Purview, cost.

**Canonical:** Decision 1–3 (Fabric mirroring, OneLake only, governance model), PostgreSQL requirements for mirroring (GP/MO tier, v14+, logical replication), cost (~€340–410/month + Power BI Pro).

**Cuts:** Introductory context (~200 words, "why a data platform", market context) can be cut to two sentences. Architecture diagram description is narrative; keep the diagram, trim the prose.

---

### `16-automated-remediation.md` — 635 words → target ~530

**Purpose:** Alert-to-fix loop, agent capabilities, safety rules.

**Canonical:** Agent capability tiers (automatic / approval / never), database troubleshooting sequence, safety rules (read-only, rate-limited, OPA gate), prompt injection protection.

**Cuts:** Intro paragraph re-explains what the doc is — cut to one sentence. Safety rules are listed well; minor prose trim.

---

### `17-roadmap-extensions.md` — 495 words → target ~420

**Purpose:** Phase 6 SRE items and Enterprise Edition extension roadmap.

**Canonical:** 8 roadmap items with phase numbers, phase 6 acceptance criteria.

**Cuts:** Each item has one paragraph of prose + a "done when" criterion — combine into a table (item, phase, done when) to eliminate the repeated prose structure.

---

### `18-claude-code-setup.md` — 2,112 words → target ~1,700

**Purpose:** Working agreement, settings files, path-scoped rules, MCP server, CLI identity.

**Canonical:** Settings files table, working agreement table (Claude decides vs engineer decides), path-scoped rules (terraform.md, terragrunt.md, hub-stacks.md, governance.md, kubernetes.md, observability.md), MCP PAT scope, CLI identity table (gh, az, kubectl).

**Note:** `.claude/rules/` directory does not exist in the repo yet. The plan entries reference rules that are described here but not yet written. Keep the descriptions; note the status.

**Cuts:** Working agreement intro (~100 words) restates the table — trim to one sentence. Each CLI tool entry has a paragraph; some prose is redundant with the table.

---

### `19-portfolio-delivery-plan.md` — 993 words → target ~700 (or ~500 if D-2B/C)

**Purpose:** Phase table with done-when criteria; (if D-2A) release documentation guidelines.

**Canonical:** Phase table (1a–6, done-when, release versions). The LinkedIn line and "Make it skimmable" section's fate depends on D-2.

**Cuts:** Working rules (lines 21–25) have three bullet points; two are general engineering discipline that belongs in CLAUDE.md, not here. Keep only the phase-specific ADR discipline rule.

---

### `20-kickoff-prompt.md` — 359 words → target ~300

**Purpose:** Paste-ready prompt for starting a new Claude Code session.

**Canonical:** The prompt text itself; ADR list (0001–0011).

**Cuts:** The ADR list in "Accepted decisions" should be updated to include ADRs 0012–0014 (accepted since the last update). Minor trim of the how-we-work section.

---

### `21-developer-experience.md` — 1,812 words → target ~1,500

**Purpose:** Consumer-facing view: golden path, workload contract summary, self-service surface, platform-owns vs team-owns.

**Canonical:** Golden path flowchart (6 steps), self-service surface table, abstraction boundary table.

**Duplications:** Workload contract summary repeats `10-workload-contract.md` — this is the consumer surface view, keep it, but verify it is consistent with doc 10 and trim any paragraph that fully restates doc 10.

**Fix:** Broken anchor `10-workload-contract.md#saleor-specifically` — update to `10-workload-contract.md` or the correct anchor once doc 10 is edited.

---

### ADRs 0001–0014 — 11,548 words total → target ~9,500

**Canonical:** All ADR numbers, status lines, Date lines, Decided by lines, and decision text. For Accepted ADRs: wording edits append one `Revised` line.

| ADR | Words | Notable cuts |
| --- | --- | --- |
| 0001 | 3,251 | Longest ADR; decision points 1–10 have context paragraphs that partially restate each other. Tighten each decision to: decision + one "Why:" sentence. Fix "old model" (line 33). Fix filename reference to doc 19. |
| 0002 | 350 | Clean. Minor prose. |
| 0003 | 1,083 | Intro context can tighten; the technical details (vault lifecycle, secrets.yaml, seed-vault.sh, rotation procedure) are canonical — keep. |
| 0004 | 306 | Clean. |
| 0005 | 338 | Clean. |
| 0006 | 370 | Clean. |
| 0007 | 398 | Clean. |
| 0008 | 424 | Clean. |
| 0009 | 337 | Clean. |
| 0010 | 799 | Fix two filename references to doc 19. Otherwise clean. |
| 0011 | 473 | Clean. |
| 0012 | 1,216 | Longest new ADR; has a 300-word "context" section that covers Saleor architecture — most of this repeats `10-workload-contract.md`. Trim to two paragraphs. Fix filename reference to doc 19. |
| 0013 | 1,374 | Has a full region-availability table (canonical) and a compliance notes section. The compliance notes are canonical. The "rejected option" narrative (~200 words for Option 2) can tighten to one paragraph. |
| 0014 | 829 | The options table is canonical. Intro context can tighten. |

---

## Session grouping

As proposed in the prompt. `.claude/rules/` does not exist; G6 is lighter than estimated.

| Session | Files | Est. words |
| --- | --- | --- |
| G1 | ADRs `0001`–`0014` | ~11,550 |
| G2 | `02`, `03`, `04`, `05`, `06`, `bootstrap.md` | ~11,100 |
| G3 | `07`, `08`, `09`, `10`, `21` | ~10,100 |
| G4 | `11`, `12`, `13` | ~13,335 |
| G5 | `enterprise-components.md`, `14`, `15`, `16`, `17` | ~12,490 |
| G6 | `18`, `19`, `20`, `CLAUDE.md` | ~4,080 |
| G7 | `00-requirements.md`, `01-overview.md`, `docs/architecture/README.md`, `README.md`, `docs/review/README.md` | ~7,540 |

**Alternative:** G6 and G7 can be merged into one session (~11,620 words, within the 15k limit) if 6 sessions are preferred. Session P makes no recommendation on this.

---

## Suspected errors

None found. Two pre-existing broken links are recorded in the broken links table above.

One flag: `20-kickoff-prompt.md` lists "ADRs 0001–0011" as the accepted decisions. ADRs 0012–0014 are also accepted. This is a stale reference, not an error — fix in G6.

---

## Removed facts log

*(Empty to start. G-sessions append entries here: fact | file | reason.)*

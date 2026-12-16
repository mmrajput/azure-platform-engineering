Write a phase walkthrough document explaining what was built, why, and what a stakeholder would want to understand.

Usage: /walkthrough <n>  (where n is the phase number, e.g. 1, 2, 3)

Steps:
1. Read `docs/architecture/19-delivery-plan.md` for the phase scope and release contents.
2. Read the git log for commits since the previous phase tag: `git log <prev-tag>..HEAD --oneline` (use `git tag` to find tags). If no tag exists yet, use the full log.
3. Read the ADRs in `docs/adr/` that were decided during this phase (look for ADRs whose status changed in this phase's commits).
4. Write `docs/walkthrough/phase-<n>.md` covering:
   - **What was built**: the components delivered, with links to the relevant architecture docs.
   - **Key decisions**: for each decided ADR, one paragraph on what was chosen, what was rejected, and why.
   - **Cost impact**: reference `docs/architecture/14-cost-estimate.md` for any resources added.
   - **Three design questions**: the questions a customer, stakeholder or interviewer is most likely to ask about this phase, with concise answers.
   - **Known gaps**: anything deferred to a later phase or an Enterprise Edition component, with the reason.
5. Run `python3 scripts/docs/check_docs.py links` and `tone` on the new file. Fix any issues before presenting.
6. Present the document to the engineer for review before committing.

Guardrails:
- Write in American English.
- Do not copy text from architecture docs — link to them instead (one fact in one place).
- Keep each section concise; this is an explainer, not a specification.

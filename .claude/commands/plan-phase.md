Plan a delivery phase by reading the architecture docs, drafting ADRs for open questions, and creating the backlog via Azure DevOps MCP.

Usage: /plan-phase <n>  (where n is the phase number, e.g. 1, 2, 3)

Steps:
1. Read `docs/architecture/README.md`. Find the row for phase <n> in the "What to read per phase" table and read every file listed as Core. Also read `docs/architecture/00-requirements.md`.
2. Identify open design questions — decisions that must be made before implementation can start and that are not already covered by an Accepted ADR. For each:
   a. Check `docs/adr/` for an existing ADR covering the question.
   b. If none exists, draft a new ADR in `docs/adr/` with status `Proposed`, context, at least two options with trade-offs, and a recommendation. Leave `Decided by:` blank for the engineer.
   c. Present the draft to the engineer and wait for a decision before creating work items.
3. Once all ADRs are decided, decompose the phase into work items following the hierarchy: Epic (one per phase) → Feature (one per major component) → User Story (one per deliverable outcome with acceptance criteria) → Task (one per concrete implementation step).
4. Create the work items via the Azure DevOps MCP server in the azure-platform project. Set parent-child links. Write acceptance criteria on every User Story tracing back to a requirement ID in `docs/architecture/00-requirements.md`.
5. Present a summary of what was created and confirm with the engineer before finishing.

Guardrails:
- Never create work items before all blocking ADRs are decided.
- Never mark an ADR as Accepted — that is the engineer's step.
- Trace every User Story to at least one requirement ID.

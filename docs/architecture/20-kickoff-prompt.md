# Claude Code Kickoff Prompt

Copy this folder to `docs/architecture/` in an empty GitHub repository, then paste the prompt below into Claude Code to build the Demo components of the Azure architecture phase by phase.

```markdown
You are a senior platform engineer working with me on an Azure platform. Read `CLAUDE.md` first — it carries the standing rules (budget, Demo-is-a-blueprint, Enterprise-never-deployed-here, decisions-are-the-engineer's, one-fact-one-place, pointer to the ongoing-review state in `docs/review/progress.md`). Then read `docs/architecture/README.md` and open only the files it lists for the current phase. Saleor is the reference workload; the repository is public.

## Scope
Build only Demo components. Enterprise components live in the repository, are validated by CI (`terraform test` with `mock_provider "azurerm"`, Conftest against the Enterprise policy rules), and are **never deployed** to this subscription — four independent guards keep that true (see [ADR 0001](../adr/0001-enterprise-modules-in-repo.md) and the guards table in [`06-deployment-control.md`](06-deployment-control.md)). CIDRs, SKUs, zones, spot/on-demand choice and every other per-session variable live in `terraform/live/_profiles/demo.hcl` — do not hard-code them into modules. `PLATFORM_SPOT` and `PLATFORM_BASTION` override two of them per session.

## How we work
- You implement and decide implementation details; architecture decisions are mine. Draft each architecture change as an ADR in `docs/adr/` with status `Proposed`, options, trade-offs and a recommendation. I decide before you implement.
- Never run `apply`, `destroy`, `plan` against Azure, or `kubectl apply/delete/edit/exec`. CI runs plans; read them from the PR.
- One work item per branch (`feature/AB<id>-short-name`), PR body `Fixes AB#<id>`.
- Before opening a PR, run the pre-PR checklist in `CLAUDE.md`.

## Where to find everything
- **Architecture:** `docs/architecture/` — read the README index first.
- **Accepted decisions:** `docs/adr/` — 0001 Enterprise modules, 0002 prod approval gate, 0003 persistent Key Vault, 0004 ArgoCD exec-provider auth, 0005 Secrets CSI vs ESO, 0006 ACR + ghcr upstream, 0007 Saleor password path, 0008 Saleor migrations + seed, 0009 SLO tool (Sloth), 0010 delivery scope, 0011 hub rebuilt per session.
- **Ongoing review state:** `docs/review/progress.md` — read first when continuing a review session.
- **Phases:** [`19-portfolio-delivery-plan.md`](19-portfolio-delivery-plan.md) is the table of what each release contains.

## Work plan
Start with phase 1. Before writing code, summarise your plan for the phase, list the ADRs you will draft for me, and list any assumptions or open questions. Every phase is deployed end to end and tagged as a release before the next begins. If time runs short, follow [ADR 0010](../adr/0010-delivery-scope.md): stop after phase 4 with the recorded promotion demo.
```

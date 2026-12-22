# Implementation Workflow: Azure DevOps, MCP and GitHub

*Owner: Mahmood Rajput · Status: planned · Requirements: OR-03*

Azure DevOps Boards holds the work, GitHub holds the code, and Claude Code connects them through the Azure DevOps MCP server and the gh CLI; a human approves the backlog, every architecture decision and every merge.

```mermaid
flowchart LR
    DOC[[Architecture document]]
    ME([Platform engineer<br/>decides, reviews, approves])

    subgraph AI[Claude Code]
        direction TB
        PLAN[Plan: break design<br/>into work items]
        IMPL[Implement: branch,<br/>code, tests]
    end

    subgraph ADO[Azure DevOps Boards]
        direction TB
        BACKLOG[Epics, features,<br/>user stories]
        SPRINT[Sprint board<br/>New · Active · Resolved · Closed]
        BACKLOG --> SPRINT
    end

    subgraph GH[GitHub]
        direction TB
        PR[Pull request<br/>Fixes AB#id]
        CI[GitHub Actions<br/>plan, lint, scan]
        MAIN[main branch]
        PR --> CI --> MAIN
    end

    AZ[(Azure<br/>Terraform via Actions<br/>+ ArgoCD)]

    DOC --> PLAN
    PLAN -->|Azure DevOps MCP:<br/>create items| BACKLOG
    ME -->|prioritise| SPRINT
    SPRINT -->|Azure DevOps MCP:<br/>pick item| IMPL
    IMPL -->|gh CLI:<br/>open PR| PR
    ME -->|review, merge| PR
    MAIN -->|Boards integration:<br/>item to Resolved| SPRINT
    ME -->|verify, close| SPRINT
    MAIN --> AZ

    classDef ai fill:#efedff,stroke:#7c3aed
    classDef ado fill:#e7f1fb,stroke:#3b82f6
    classDef gh fill:#f0efec,stroke:#57534e
    class AI ai
    class ADO ado
    class GH gh
```

1. Claude Code reads the architecture index (`docs/architecture/README.md`) and the files it lists for the phase and, through the Azure DevOps MCP server, creates epics per phase, features per component and user stories with acceptance criteria. Open design questions become ADR drafts with options, for the engineer to decide.
2. The engineer reviews and prioritizes the backlog, decides the ADRs, and moves stories into the sprint.
3. Claude Code picks the top story via MCP, sets it to Active, creates a branch and implements it.
4. With the gh CLI it opens a pull request whose description contains `Fixes AB#<id>`, which links it to the work item and moves the item to Resolved on merge. A bare `AB#<id>` only links.
5. GitHub Actions runs fmt, validate, lint, security scans, tests and plan; both the `docs / check` and `terraform / lint` workflows are required status checks on `main`. The engineer reviews and merges using **squash and merge** with the PR title as the commit message, keeping `main` as a clean, linear history of one commit per story.
6. Terraform is applied from merged `main`: the `_global` stacks by the engineer locally, everything else through the `up` and `apply` workflows (see [Deployment Control](06-deployment-control.md)). ArgoCD deploys from `main`.
7. The engineer verifies the story's acceptance criteria against what is on `main` and closes it. A story with nothing to apply (docs, CI, tests only) is closed once confirmed working on `main`. If the apply or ArgoCD sync fails, the story goes back to Active and is fixed in a new PR. Destroying the environment later does not reopen a story. Tasks have no Resolved state: New → Active → Closed.

**Guardrails:** Claude Code never merges, applies or decides architecture; every change goes through a PR with green checks and a self-review (see [PR review policy](11-security.md#pr-review-policy)); the Azure DevOps MCP token is limited to one organization that holds only this project, and the GitHub token to one repository; Claude Code's Azure access is a Reader identity (see [Claude Code Setup](18-claude-code-setup.md)). The repository itself is hardened as in [Security](11-security.md): OIDC credentials scoped to one environment, least-privilege workflow permissions, actions pinned to a commit SHA, CODEOWNERS, and secret scanning with push protection.

**Model spend:** capped with the spend limit on the Claude account and tracked per ticket with `/cost`. No separate AI gateway is needed for one engineer.

## Azure DevOps scope and cost

Azure DevOps is used for work tracking only — Boards with the Agile process, the MCP server and the GitHub integration; no pipelines, repos, artifacts or Test Plans. Hours are tracked on tasks using the Original Estimate, Remaining Work and Completed Work fields, and roll up automatically to the parent feature and epic.

| Service | Use here | Cost |
| --- | --- | --- |
| Azure Boards | Epics, features, stories, sprint board | Free, first 5 users on the Basic plan |
| Azure DevOps MCP server | Claude Code creates, picks and updates work items | Free, runs under a scoped PAT |
| Azure Boards GitHub integration | `Fixes AB#<id>` links, item moves to Resolved on merge | Free |
| Azure Pipelines, Repos, Artifacts, Test Plans | Not used | — |

The organization is linked to the Azure subscription for billing, so any Azure DevOps charge would appear on that subscription and count toward the €500 cap. Nothing billable is switched on: Test Plans (per user) and GitHub Advanced Security for Azure DevOps (per committer) stay off; scanning runs in Actions with Trivy and Checkov instead.

The one limit that affects the MCP loop is the per-identity throughput cap of 200 TSTUs in a sliding five-minute window. Batch work item creation, cache board queries instead of re-polling, and back off on HTTP 429 rather than retrying immediately.

**GitHub-native teams** run the same loop with GitHub Issues and a Projects board through the gh CLI and `Closes #<id>` in the PR, with no MCP server.

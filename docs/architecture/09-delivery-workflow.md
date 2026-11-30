# Implementation Workflow: Azure DevOps, MCP and GitHub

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
        SPRINT[Sprint board<br/>To Do, Doing, Done]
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
    MAIN -->|Boards integration:<br/>item to Done| SPRINT
    MAIN --> AZ

    classDef ai fill:#efedff,stroke:#7c3aed
    classDef ado fill:#e7f1fb,stroke:#3b82f6
    classDef gh fill:#f0efec,stroke:#57534e
    class AI ai
    class ADO ado
    class GH gh
```

1. Claude Code reads the architecture index (`docs/architecture/README.md`) and the files it lists for the phase and, through the Azure DevOps MCP server, creates epics per phase, features per component and user stories with acceptance criteria. Open design questions become ADR drafts with options, for the engineer to decide.
2. The engineer reviews and prioritises the backlog, decides the ADRs, and moves stories into the sprint.
3. Claude Code picks the top story via MCP, sets it to Doing, creates a branch and implements it.
4. With the gh CLI it opens a pull request whose description contains `Fixes AB#<id>`, which links it to the work item and moves the item to Done on merge. A bare `AB#<id>` only links.
5. GitHub Actions runs fmt, validate, lint, security scans, tests and plan; the engineer reviews and merges.
6. Terraform is applied from merged `main`: the `_global` stacks by the engineer locally, everything else through the `up` and `apply` workflows (see [Deployment Control](06-deployment-control.md)). ArgoCD deploys from `main`.

**Guardrails:** Claude Code never merges, applies or decides architecture; branch protection requires review and green CI; the Azure DevOps MCP token is scoped to one project and the GitHub token to one repository; Claude Code's Azure access is a Reader identity (see [Claude Code Setup](18-claude-code-setup.md)). The repository itself is hardened as in [Security](11-security.md): OIDC credentials scoped to one environment, least-privilege workflow permissions, actions pinned to a commit SHA, CODEOWNERS, and secret scanning with push protection.

**Model spend:** capped with the spend limit on the Claude account and tracked per ticket with `/cost`. No separate AI gateway is needed for one engineer.

## Azure DevOps scope and cost

Azure DevOps is used for work tracking only. No pipelines, no repos, no artifacts; Terraform and git run from GitHub Actions and the terminal.

| Service | Use here | Cost |
| --- | --- | --- |
| Azure Boards | Epics, features, stories, sprint board | Free, first 5 users on the Basic plan |
| Azure DevOps MCP server | Claude Code creates, picks and updates work items | Free, runs under a scoped PAT |
| Azure Boards GitHub integration | `Fixes AB#<id>` links, item moves to Done on merge | Free |
| Azure Pipelines, Repos, Artifacts, Test Plans | Not used | — |

No Azure subscription is linked to the organisation for billing, so no charge is possible. The free tier has no overage billing: limits block rather than bill. Two services would cost money if enabled, so they stay off: Test Plans (per user) and GitHub Advanced Security for Azure DevOps (per committer). Scanning happens in Actions with Trivy and Checkov instead.

The one limit that affects the MCP loop is the per-identity throughput cap of 200 TSTUs in a sliding five-minute window. Batch work item creation, cache board queries instead of re-polling, and back off on HTTP 429 rather than retrying immediately.

**GitHub-native teams** run the same loop with GitHub Issues and a Projects board through the gh CLI, `Closes #<id>` in the PR, and no MCP server at all. Azure Boards with GitHub Actions is a common real-world state, because organisations with years of Boards history move delivery to GitHub while keeping the backlog where their project managers work.

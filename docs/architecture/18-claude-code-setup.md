# Claude Code Setup in the Repository

*Owner: Mahmood Rajput · Status: planned*

Claude Code works inside guardrails committed to the repo: `CLAUDE.md` for rules, `.mcp.json` for tools, `.claude/settings.json` for permissions and hooks. These are guardrails against mistakes, not a security boundary — a command written another way can slip past a rule. The real boundary is the read-only identity Claude Code runs as (`sp-claude-reader`).

| File | Purpose |
| --- | --- |
| `CLAUDE.md` | Short platform rules Claude reads at every session start |
| `.mcp.json` | Azure DevOps MCP server only; GitHub and Azure are used through the gh and az CLIs |
| `.claude/rules/*.md` | Domain rules scoped to file paths, loaded on demand |
| `.claude/settings.json` | Permissions, hooks and environment, committed and shared |
| `.claude/settings.local.json` | Personal overrides, git-ignored |
| `.claude/commands/` | Reusable workflows such as `/plan-phase`, `/pick-ticket`, `/review` |
| `.claude/agents/` | Review subagents for Terraform, Kubernetes and security |

## Working agreement

Claude Code acts as a senior engineer who proposes; the engineer decides architecture and merges. Every ADR in the repository is decided and signed by the engineer, because those are the design decisions a customer or stakeholder will want to understand.

| Claude decides, and notes in the PR description | Claude drafts as an ADR with options, the engineer decides |
| --- | --- |
| Module internals: variable and output shapes, `for_each` structure, local names | Anything that adds, removes or changes a component in `docs/architecture/` |
| Resource naming and tagging within the conventions | Which Azure service or feature fills a requirement when several would |
| SKU and tier choices within the env.hcl settings | Anything that cannot be undone, such as a state migration or a resource with a delete lock |
| Where a rule belongs: CLAUDE.md, a path-scoped rule, or a hook | Spending that moves the monthly estimate by more than ~20% |
| Test cases for the module's definition of done | A change to the phase boundaries or delivery order |

An ADR draft states context, options, trade-offs and Claude's recommendation, ending with `Decided by: <engineer>` left blank. The engineer fills it in and only then does the implementing PR open.

At the end of each phase, `/walkthrough <n>` produces a short explainer in `docs/walkthrough/`: what was built, the decisions behind it, and the design questions a stakeholder is likely to ask.

## CLAUDE.md

The committed file at the repo root (`CLAUDE.md`) carries the platform rules and a short **Standing rules** section that every session must follow without being re-told: budget, Base-Edition-is-a-blueprint, only-Base-Edition-here, ADR-discipline, decisions-are-the-engineer's, one-fact-one-place. Each rule is one or two lines with a link to the doc that holds the detail, so `CLAUDE.md` stays short enough to load into every session. Read `CLAUDE.md` for the current text; this doc describes its shape, not a second copy.

## Path-scoped rules

Rules in `.claude/rules/` carry `paths` frontmatter and load only when Claude reads or edits a matching file, so a governance ticket never loads the Kubernetes rules.

```text
.claude/rules/
├── terraform.md      # paths: ["terraform/**/*.tf"]
├── terragrunt.md     # paths: ["terraform/live/**/*.hcl"]
├── hub-stacks.md     # paths: ["terraform/live/hub/**"]
├── governance.md     # paths: ["terraform/live/_global/**", "terraform/modules/governance/**", "terraform/modules/foundation/**"]
├── kubernetes.md     # paths: ["gitops/**"]
└── observability.md  # paths: ["gitops/addons/observability/**", "terraform/modules/monitoring/**", "terraform/modules/alerts/**", "terraform/live/hub/alerts/**"]
```

```markdown
---
paths:
  - "terraform/**/*.tf"
---
# Terraform rules
- Pin provider versions; commit .terraform.lock.hcl.
- Tag every resource: env, owner, cost-center, edition.
- No public IPs on NICs. All PaaS behind private endpoints.
- Module interfaces follow terraform/modules/network. Read it first.
```

- `terraform.md` also carries the subscription rule: every environment takes `subscription_id` as a variable, and every resource name includes its environment.
- `terragrunt.md` carries the wiring rules: every stack includes `root.hcl`; cross-stack values come only from `dependency` blocks; mock outputs are allowed for `validate` and `plan` only, never for `apply` or `destroy`; a unit that creates hub resources includes `hub-provider.hcl`; environment values belong in `env.hcl`, never in a stack; every stack carries the standard `exclude` block reading `include.root.locals.enabled`; sizing comes from `env.hcl`, never from editing a stack; Enterprise components get no stack folders. Whether a stack is deployed is decided only in the deployment lists, and removing a stack from a list requires destroying it first in the same PR.
- `hub-stacks.md` carries the hub stack naming rule and the 30-minute apply limit.
- `governance.md` carries the persistent-layer rules: `_global` stacks (`foundation`, `governance`, `monitoring`, `github`) get `prevent_destroy` from the `env.hcl` flag, are planned and applied by the engineer only, and every policy rule gets a matching Conftest rule with the same `edition` condition.
- `observability.md` carries the rules in [Observability](12-observability.md): Azure Monitor and Log Analytics for Azure resources, the self-hosted stack for Kubernetes, never Managed Prometheus or Container Insights, a diagnostic setting in every Azure resource module, no alert rules in Grafana, and dashboards as JSON in Git.

## MCP server and CLIs

The server is configured in [`.mcp.json`](../../.mcp.json): a pinned package version, PAT authentication, and only the `core`, `work` and `work-items` tool domains.

**No secrets in `.mcp.json`.** The committed file references two environment variables and nothing else:

| Variable | Purpose | Where it is set |
| --- | --- | --- |
| `AZURE_DEVOPS_ORG` | Azure DevOps organization slug the MCP server points at | Shell profile or a direnv `.envrc` outside the repo |
| `AZURE_DEVOPS_PAT_B64` | Base64 of `email:token`. The token is limited to this organization with work items read and write; a token cannot be limited to one project, so the organization holds only this project | Shell profile or a direnv `.envrc` outside the repo |

A missing variable makes the MCP server fail to start; it does not leak into the repository. The package version in `args` is pinned and bumped by an ADR, not by `latest`.

| Tool | Used for | Access |
| --- | --- | --- |
| Azure DevOps MCP server | Create, pick and update work items, sprints and backlog | Token limited to one organization, work items read and write |
| gh CLI | Branches, pull requests, CI status and plan output | Fine-grained token for one repo, no admin rights |
| az CLI | Read resource state and costs | A dedicated service principal, `sp-claude-reader`, created in `_global/foundation`. **Reader and Cost Management Reader are assigned at individual resource-group scope** (`rg-hub-*`, `rg-dev-*`, `rg-prod-*`, `_global/*`), never at subscription scope, so Claude Code cannot enumerate unrelated resources in the engineer's personal subscription. No data-plane roles, so it cannot read secrets, state or storage. See the full identity list in [Security](11-security.md) |
| kubectl | Read cluster state in dev | The same principal with Azure Kubernetes Service RBAC Reader on the dev cluster, which excludes Secrets |
| Terraform MCP server | Not used; add only if Claude keeps getting new azurerm provider versions wrong | No credentials |

Claude Code never uses the engineer's own `az login`. `.claude/settings.json` points it at a separate configuration directory, so the engineer's Owner session is never in reach:

```json
"env": {
  "AZURE_CONFIG_DIR": "/home/rajput/.config/claude-azure",
  "KUBECONFIG": "/home/rajput/.config/claude-azure/kubeconfig"
}
```

Use absolute paths: Claude Code does not expand `${HOME}` in `env` values, so a `${HOME}` path becomes a literal folder in the repository (this put an `az` config folder on `main` once; see AB#60). The principal signs in there with a certificate kept outside the repository. Package names and flags change often; check each server's README and the Claude Code settings documentation for environment variable expansion before setup.

## Permissions

The committed `.claude/settings.json` at the repo root carries the full ruleset. Read that file for the exact patterns; this doc explains how it is constructed.

**Principles**

- **Allow rules keep the wildcard after the subcommand** (`Bash(terraform validate *)`), so each one allows only the command it names.
- **Deny rules may put the wildcard earlier** (`Bash(az * keys *)`), because they only ever block.
- **Local `terraform plan` is allowed.** It is read-only through the `sp-claude-reader` identity, and the docs — in particular [Testing](07-testing.md) and [Deployment Workflow](08-deployment-workflow.md) — describe plan-based work. Azure plans with full outputs still come from the PR checks in CI, read via `gh pr checks` and `gh run view`.
- **`terraform init` without `-backend=false` is in `ask`,** not `allow`: a backend init writes to the state account and the engineer approves it on the first call per module.
- **Integration-test blocks are listed explicitly.** `Bash(terraform test)` is allowed, but `Bash(terraform test -chdir=*tests-integration*)` and `Bash(terraform test -chdir=*/tests-integration*)` are denied, because integration tests apply real resources and must run only in CI on a module version tag. The two forms cover both `-chdir=terraform/modules/x/tests-integration` and `-chdir=./tests-integration` from inside a module.
- **Writes against `_global` and `prod` paths and resource groups are blocked by `block-prod.sh`,** not by permission rules, because the rules match command strings and the hook can inspect arguments.
- **`terragrunt run --all plan` is allowed; `run --all apply` and `run --all destroy` are denied.** Apply and destroy run only through the workflows.

Any change to the permissions file is called out in the PR description with the reason.

## Hooks

```json
"hooks": {
  "PreToolUse": [{ "matcher": "Bash", "hooks": [
    { "type": "command", "command": "\"$CLAUDE_PROJECT_DIR\"/.claude/hooks/block-prod.sh" },
    { "type": "command", "command": "\"$CLAUDE_PROJECT_DIR\"/.claude/hooks/pre-pr.sh" }
  ] }],
  "PostToolUse": [{ "matcher": "Edit|Write", "hooks": [
    { "type": "command", "command": "\"$CLAUDE_PROJECT_DIR\"/.claude/hooks/fmt.sh" }
  ] }]
}
```

- `block-prod.sh` reads the command from the hook input, splits it on `&&`, `||`, `;`, `|` and `&`, and exits with code 2 (which blocks it) when any part:
  - runs `terraform` or `terragrunt` with a write subcommand (`apply`, `destroy`, `import`, `state`), wherever the subcommand appears among the flags; for `terragrunt`, `run` is blocked only when paired with a write subcommand later in the same segment, so `terragrunt run --all plan` still passes
  - runs `kubectl` with a write verb, or while the current context contains `prod`
  - runs `az` with a write verb (`create`, `delete`, `update`, `set`, `start`, `stop`, `restart`, `purge`, `login`, `logout`)
  - names a prod resource group (`rg-prod-`) or a path under `terraform/live/prod/` or `terraform/live/_global/`, unless the executable is a read-only inspector (`git`, `cat`, `grep`, `rg`, `ls`, `find`, `wc`, `awk`, `sed`, `head`, `tail`, `less`)

  It looks at tokens, not at words anywhere in the string, so a commit message mentioning "apply" passes. **This hook is a guard against mistakes, not a security boundary.** A determined caller can bypass it with `bash -c`, `sh <(...)`, writing a script and executing it, env-var prefixes with unusual quoting, or any other construction that hides the subcommand token from the splitter. The real boundary is the identity Claude Code runs with, which has read-only rights (`sp-claude-reader`).
- `pre-pr.sh` does nothing unless the command is `gh pr create`; then it runs the pre-PR checks, including `terraform test` in every changed module, and blocks the PR until they pass. Instructions are advisory; a hook is deterministic, so Claude cannot open a PR with failing checks. It runs at PR time rather than at the end of every turn, so Claude can still stop to ask a question.
- `fmt.sh` runs `terraform fmt`, `terragrunt hcl fmt --file` or `yamllint` on the file Claude just edited.

## Commands and review agents

| Name | What it does |
| --- | --- |
| `/plan-phase <n>` | Reads `docs/architecture/README.md` and the files it lists for phase \<n>, drafts ADRs for the open questions, and creates epics, features and stories via Azure DevOps MCP once the engineer has decided them |
| `/walkthrough <n>` | Writes docs/walkthrough/phase-\<n>.md: what was built, why each decision was made, what was rejected, and three key design questions about it |
| `/pick-ticket` | Takes the top story, sets it to Active, creates the branch and writes a short plan |
| `/review` | Runs the three review agents on the diff and summarizes their findings |
| `terraform-reviewer` | Naming, tags, pinned versions, private endpoints, no public IPs; module tests meet the definition of done |
| `k8s-reviewer` | Resource limits, PodDisruptionBudgets, NetworkPolicy, non-root containers, images from ACR by digest |
| `security-reviewer` | Secrets, RBAC, Key Vault access, checkov findings |

Each reviewer reports only gaps that affect correctness or a requirement stated in `docs/architecture/` or in an ADR, and treats style preferences as optional.

## Command sequence

One pass per phase, one branch per story:

```
/plan-phase <n>       populate the backlog for the phase (ADRs decided first)
    ↓
/pick-ticket          pick the top story, create the branch, approve the plan
    ↓
  implement           write code, run checks
    ↓
/review               catch gaps before the PR
    ↓
  gh pr create        pre-pr.sh enforces checks; engineer reviews and merges
    ↓
  repeat /pick-ticket → /review → PR until all stories in the phase are closed
    ↓
/walkthrough <n>      document what was built and why; close the phase
```

Phases 1a and 1b skipped `/plan-phase` because the backlog was imported manually. From Phase 2 onwards the full sequence applies.

## Making a limited budget last

- One ticket per session: `/clear` between tickets and `/compact` in long ones.
- Plan first in plan mode, then implement; a rejected plan costs far less than rejected code.
- Use a cheaper model via `/model` for routine edits, and the strongest model for plans and reviews.
- Review the diff only, not the whole repo, and track spend per ticket with `/cost`. Set a monthly spend limit on the Claude account.

Sources: [Claude Code permissions](https://code.claude.com/docs/en/permissions)

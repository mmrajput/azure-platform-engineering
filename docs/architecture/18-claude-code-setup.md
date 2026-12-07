# Claude Code Setup in the Repository

Claude Code works inside guardrails committed to the repo: `CLAUDE.md` for rules, `.mcp.json` for tools, `.claude/settings.json` for permissions and hooks. Claude Code enforces the permission rules itself, so they hold even if the model ignores an instruction. They are still guardrails against mistakes, not a security boundary: a command written another way can slip past a rule. The boundary is the identity Claude Code runs with, which can read and nothing else.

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

Claude Code acts as a senior engineer who proposes; the engineer decides architecture and merges. Every ADR in the repository is decided and signed by the engineer, because those are the decisions an interviewer will ask about.

| Claude decides, and notes in the PR description | Claude drafts as an ADR with options, the engineer decides |
| --- | --- |
| Module internals: variable and output shapes, `for_each` structure, local names | Anything that adds, removes or changes a component in `docs/architecture/` |
| Resource naming and tagging within the conventions | Which Azure service or feature fills a requirement when several would |
| SKU and tier choices already allowed by the profile | Anything that cannot be undone, such as a state migration or a resource with a delete lock |
| Where a rule belongs: CLAUDE.md, a path-scoped rule, or a hook | Spending that moves the monthly estimate by more than ~20% |
| Test cases for the module's definition of done | A change to the phase boundaries or delivery order |

An ADR draft states the context, the options, the trade-offs and Claude's recommendation, and ends with `Decided by: <engineer>` left blank. The engineer fills it in, edits what they disagree with, and only then does the implementing PR open. That record is written while the reasoning is fresh, and it is the engineer's own.

At the end of each phase, `/walkthrough <n>` produces a short explainer in `docs/walkthrough/`: what was built, the decisions behind it, and the questions an interviewer is likely to ask. Read that rather than the diff.

## CLAUDE.md

The committed file at the repo root (`CLAUDE.md`) carries the platform rules and a short **Standing rules** section that every session must follow without being re-told: budget, Base-Edition-is-a-blueprint, only-Base-Edition-here, ADR-discipline, decisions-are-the-engineer's, one-fact-one-place, and the pointer to `docs/review/progress.md` for ongoing review work. Each rule is one or two lines with a link to the doc that holds the detail, so `CLAUDE.md` stays short enough to load into every session. Read `CLAUDE.md` for the current text; this doc describes its shape, not a second copy.

## Path-scoped rules

Rules in `.claude/rules/` carry `paths` frontmatter and load only when Claude reads or edits a matching file, so a governance ticket never loads the Kubernetes rules.

```text
.claude/rules/
├── terraform.md      # paths: ["terraform/**/*.tf"]
├── terragrunt.md     # paths: ["terraform/live/**/*.hcl"]
├── hub-stacks.md     # paths: ["terraform/live/hub/**"]
├── governance.md     # paths: ["terraform/live/_global/**", "terraform/modules/governance/**", "terraform/modules/foundation/**"]
├── kubernetes.md     # paths: ["gitops/**"]
└── observability.md  # paths: ["gitops/addons/observability/**", "terraform/modules/monitoring/**", "terraform/modules/alerts/**", "terraform/live/hub/04-observability/**"]
```

```markdown
---
paths:
  - "terraform/**/*.tf"
---
# Terraform rules
- Pin provider versions; commit .terraform.lock.hcl.
- Tag every resource: env, owner, cost-center, profile.
- No public IPs on NICs. All PaaS behind private endpoints.
- Module interfaces follow terraform/modules/network. Read it first.
```

- `terraform.md` also carries the subscription rule: every environment takes `subscription_id` as a variable, and every resource name includes its environment.
- `terragrunt.md` carries the wiring rules: every stack includes `root.hcl`; cross-stack values come only from `dependency` blocks; mock outputs are allowed for `validate`, `plan` and `destroy` only; environment values belong in `env.hcl` or a profile file, never in a stack; every stack carries the standard `exclude` block reading `include.root.locals.enabled`; sizing comes from the profile, never from editing a stack; Enterprise components get no stack folders. Whether a stack is deployed is decided only in the deployment lists, and removing a stack from a list requires destroying it first in the same PR.
- `hub-stacks.md` carries the numbered-stack rule and the 30-minute apply limit.
- `governance.md` carries the persistent-layer rules: `_global` stacks set `prevent_destroy`, are applied by the engineer only, and every policy rule gets a matching Conftest rule with the same `profile` condition.
- `observability.md` carries the rules in [Observability](12-observability.md): Azure Monitor and Log Analytics for Azure resources, the self-hosted stack for Kubernetes, never Managed Prometheus or Container Insights, a diagnostic setting in every Azure resource module, no alert rules in Grafana, and dashboards as JSON in Git.

## MCP server and CLIs

```json
{
  "mcpServers": {
    "azure-devops": {
      "command": "npx",
      "args": ["-y", "@azure-devops/mcp@<pinned-version>", "${AZURE_DEVOPS_ORG}"],
      "env": {
        "AZURE_DEVOPS_ORG": "${AZURE_DEVOPS_ORG}",
        "AZURE_DEVOPS_EXT_PAT": "${AZURE_DEVOPS_EXT_PAT}"
      }
    }
  }
}
```

**No secrets in `.mcp.json`.** The committed file references two environment variables and nothing else:

| Variable | Purpose | Where it is set |
| --- | --- | --- |
| `AZURE_DEVOPS_ORG` | Azure DevOps organisation slug the MCP server points at | Shell profile or a direnv `.envrc` outside the repo |
| `AZURE_DEVOPS_EXT_PAT` | Personal access token, scoped to one project, work items read and write | Shell profile or a direnv `.envrc` outside the repo |

A missing variable makes the MCP server fail to start; it does not leak into the repository. The package version in `args` is pinned on first use and bumped by an ADR, not by `latest`.

| Tool | Used for | Access |
| --- | --- | --- |
| Azure DevOps MCP server | Create, pick and update work items, sprints and backlog | Token scoped to one project, work items read and write |
| gh CLI | Branches, pull requests, CI status and plan output | Fine-grained token for one repo, no admin rights |
| az CLI | Read resource state and costs | A dedicated service principal, `sp-claude-reader`, created in `_global/foundation`. **Reader and Cost Management Reader are assigned at individual resource-group scope** (`rg-hub-*`, `rg-dev-*`, `rg-prod-*`, `_global/*`), never at subscription scope, so Claude Code cannot enumerate unrelated resources in the engineer's personal subscription. No data-plane roles, so it cannot read secrets, state or storage. See the full identity list in [Security](11-security.md) |
| kubectl | Read cluster state in dev | The same principal with Azure Kubernetes Service RBAC Reader on the dev cluster, which excludes Secrets |
| Terraform MCP server | Not used; add only if Claude keeps getting new azurerm provider versions wrong | No credentials |

Claude Code never uses the engineer's own `az login`. `.claude/settings.json` points it at a separate configuration directory, so the engineer's Owner session is never in reach:

```json
"env": {
  "AZURE_CONFIG_DIR": "${HOME}/.config/claude-azure",
  "KUBECONFIG": "${HOME}/.config/claude-azure/kubeconfig"
}
```

The principal signs in there with a certificate kept outside the repository. Package names and flags change often; check each server's README and the Claude Code settings documentation for environment variable expansion before setup.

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
| `/walkthrough <n>` | Writes docs/walkthrough/phase-\<n>.md: what was built, why each decision was made, what was rejected, and the three questions an interviewer would ask about it |
| `/pick-ticket` | Takes the top story, sets it to Doing, creates the branch and writes a short plan |
| `/review` | Runs the three review agents on the diff and summarises their findings |
| `terraform-reviewer` | Naming, tags, pinned versions, private endpoints, no public IPs; module tests meet the definition of done |
| `k8s-reviewer` | Resource limits, PodDisruptionBudgets, NetworkPolicy, non-root containers, images from ACR by digest |
| `security-reviewer` | Secrets, RBAC, Key Vault access, checkov findings |

Each reviewer reports only gaps that affect correctness or a requirement stated in `docs/architecture/` or in an ADR, and treats style preferences as optional. A reviewer asked for findings will always produce some; chasing all of them yields needless abstraction and tests for cases that cannot happen.

## Making a limited budget last

- One ticket per session: `/clear` between tickets and `/compact` in long ones.
- Plan first in plan mode, then implement; a rejected plan costs far less than rejected code.
- Use a cheaper model via `/model` for routine edits, and the strongest model for plans and reviews.
- Review the diff only, not the whole repo, and track spend per ticket with `/cost`. Set a monthly spend limit on the Claude account.

Sources: [Claude Code permissions](https://code.claude.com/docs/en/permissions)

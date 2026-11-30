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

```markdown
# Platform rules
- Stack: Azure (AKS, Key Vault, PostgreSQL Flexible Server, ACR, Blob), Terraform with Terragrunt (governance included), ArgoCD, Azure DevOps Boards, GitHub, GitHub Actions.
- You never run terraform or terragrunt apply, destroy, import or state commands, never plan against Azure, and never run kubectl apply/delete/edit/exec or az create/delete/update. Plans run in CI; read them with gh pr checks and gh run view.
- One owner per object: Terragrunt for the Azure API, ArgoCD for the Kubernetes API. Never manage a Kubernetes object from Terraform except the ArgoCD bootstrap and cluster secrets. See docs/architecture/08-deployment-workflow.md.
- Secrets live in Key Vault only. Never commit secrets, kubeconfigs, state files or subscription IDs.
- One work item per branch: feature/AB<id>-short-name. The PR description contains "Fixes AB#<id>".
- Follow existing patterns: read terraform/modules/network before writing any new module.
- The platform is application-agnostic. Never assume the workload's language, framework or database. Saleor is the reference workload only; application-specific configuration belongs in Helm values, never in a Terraform module.
- Write simple, readable code a junior engineer can follow. Prefer the obvious construction over the clever one. Comment why a choice was made, not what the line does.
- The design lives in docs/architecture/. Read docs/architecture/README.md first, then only the files it lists for the current phase or task. Never read the whole folder.
- You decide implementation details and note them in the PR. Architecture decisions are drafted as ADRs in docs/adr/ with options and a recommendation, and decided by the engineer before implementation.
- Modules in terraform/modules are plain Terraform. Wiring between stacks lives only in terraform/live as Terragrunt dependency blocks; never use terraform_remote_state.
- Every module ships with tests in tests/ (terraform test, plan only, mock provider). A module change without matching tests is not done.
- Before opening a PR: terragrunt hcl fmt --check, terragrunt hcl validate, terraform fmt -recursive, terraform validate, tflint, checkov, terraform test in each changed module, conftest verify on policy/, kubeconform. A hook runs them again when you call gh pr create.
- Keep changes small.

Keep this file short. Domain rules live in `.claude/rules/`, loaded only when Claude touches matching files. A long CLAUDE.md gets ignored.
```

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
    "azure-devops": { "command": "npx", "args": ["-y", "@azure-devops/mcp@<pinned-version>", "<your-org>"] }
  }
}
```

| Tool | Used for | Access |
| --- | --- | --- |
| Azure DevOps MCP server | Create, pick and update work items, sprints and backlog | Token scoped to one project, work items read and write |
| gh CLI | Branches, pull requests, CI status and plan output | Fine-grained token for one repo, no admin rights |
| az CLI | Read resource state and costs | A dedicated service principal, `sp-claude-reader`, created in `_global/foundation` with Reader on the platform resource groups and Cost Management Reader; no data-plane roles, so it cannot read secrets, state or storage |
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

```json
{
  "permissions": {
    "allow": [
      "Bash(terraform fmt *)", "Bash(terraform init -backend=false *)", "Bash(terraform validate *)",
      "Bash(terraform test)", "Bash(terraform test -verbose)", "Bash(terraform test -filter=*)",
      "Bash(terragrunt hcl fmt *)", "Bash(terragrunt hcl validate *)", "Bash(terragrunt dag graph *)",
      "Bash(conftest test *)", "Bash(conftest verify *)",
      "Bash(tflint *)", "Bash(checkov *)", "Bash(kubeconform *)", "Bash(helm template *)", "Bash(kustomize build *)",
      "Bash(kyverno test *)",
      "Bash(git status)", "Bash(git diff *)", "Bash(git log *)", "Bash(git checkout -b *)", "Bash(git add *)", "Bash(git commit *)",
      "Bash(kubectl get pods *)", "Bash(kubectl get deployments *)", "Bash(kubectl get events *)", "Bash(kubectl describe pod *)", "Bash(kubectl logs *)",
      "Bash(gh pr create *)", "Bash(gh pr view *)", "Bash(gh pr checks *)", "Bash(gh run view *)",
      "Bash(az account show)", "Bash(az resource list *)", "Bash(az resource show *)",
      "Bash(az aks show *)", "Bash(az aks list *)", "Bash(az monitor metrics list *)",
      "mcp__azure-devops"
    ],
    "ask": ["Bash(git push *)"],
    "deny": [
      "Bash(terraform apply *)", "Bash(terraform destroy *)", "Bash(terraform state *)", "Bash(terraform import *)",
      "Bash(terraform plan *)", "Bash(terraform test *tests-integration*)",
      "Bash(terragrunt apply *)", "Bash(terragrunt destroy *)", "Bash(terragrunt state *)", "Bash(terragrunt plan *)",
      "Bash(terragrunt run *)", "Bash(terragrunt backend *)",
      "Bash(kubectl apply *)", "Bash(kubectl delete *)", "Bash(kubectl edit *)", "Bash(kubectl exec *)",
      "Bash(kubectl patch *)", "Bash(kubectl get secret*)", "Bash(kubectl describe secret*)",
      "Bash(az login *)", "Bash(az * create *)", "Bash(az * delete *)", "Bash(az * update *)",
      "Bash(az * keys *)", "Bash(az * credential *)", "Bash(az * secret *)",
      "Bash(gh pr merge *)", "Bash(gh api *)", "Bash(gh secret *)",
      "Read(**/*.tfstate)", "Read(**/.env*)", "Read(**/kubeconfig*)", "Read(~/.config/claude-azure/**)"
    ]
  }
}
```

Allow rules keep the wildcard after the subcommand, so each one allows only the command it names. Deny rules may put it earlier (`az * keys *`), because they only ever block. Claude never plans against Azure: plan output, with all Azure values, comes from the PR checks.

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

- `block-prod.sh` reads the command from the hook input, splits it on `&&`, `;` and pipes, and exits with code 2 (which blocks it) when any part:
  - runs `terraform` or `terragrunt` with a write subcommand (`apply`, `destroy`, `import`, `state`, `run`), wherever the subcommand appears among the flags
  - runs `kubectl` with a write verb, or while the current context is prod
  - runs `az` with a write verb (`create`, `delete`, `update`, `set`, `start`, `stop`)
  - names a prod resource group (`rg-prod-`) or a path under `terraform/live/prod/` or `terraform/live/_global/`

  It looks at the subcommand, not at words anywhere in the string, so a commit message mentioning "apply" passes.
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

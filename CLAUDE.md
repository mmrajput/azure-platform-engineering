# Platform rules

- Stack: Azure (AKS, Key Vault, PostgreSQL Flexible Server, ACR, Blob), Terraform with Terragrunt (governance included), ArgoCD, Azure DevOps Boards, GitHub, GitHub Actions.
- You never run `terraform` or `terragrunt` apply, destroy, import or state commands, and never run `kubectl apply/delete/edit/exec` or `az create/delete/update`. Local `terraform plan` is allowed (read-only via the `sp-claude-reader` identity); Azure plans still come from CI via `gh pr checks` and `gh run view`.
- One owner per object: Terragrunt for the Azure API, ArgoCD for the Kubernetes API. Never manage a Kubernetes object from Terraform except the ArgoCD bootstrap and cluster secrets. See [`docs/architecture/08-deployment-workflow.md`](docs/architecture/08-deployment-workflow.md).
- Secrets live in Key Vault only. Never commit secrets, kubeconfigs, state files or subscription IDs.
- One work item per branch: `feature/AB<id>-short-name`. The PR description contains `Fixes AB#<id>`.
- Follow existing patterns: read `terraform/modules/network` before writing any new module.
- The platform is application-agnostic. Never assume the workload's language, framework or database. Saleor is the reference workload only; application-specific configuration belongs in Helm values, never in a Terraform module.
- Write simple, readable code a junior engineer can follow. Prefer the obvious construction over the clever one. Comment why a choice was made, not what the line does.
- The design lives in `docs/architecture/`. Read `docs/architecture/README.md` first, then only the files it lists for the current phase or task. Never read the whole folder.
- Docs use American English (matches Microsoft, Kubernetes and tool documentation); product names, code and quotes stay as written. `check_docs.py tone` enforces it.
- Requirements are the yardstick: trace every design decision, ADR and fix to a requirement ID in [`docs/architecture/00-requirements.md`](docs/architecture/00-requirements.md).
- You decide implementation details and note them in the PR. Architecture decisions are drafted as ADRs in `docs/adr/` with options and a recommendation, and decided by the engineer before implementation.
- Modules in `terraform/modules` are plain Terraform. Wiring between stacks lives only in `terraform/live` as Terragrunt dependency blocks; never use `terraform_remote_state`.
- Every module ships with tests in `tests/` (`terraform test`, `plan` only, mock provider). A module change without matching tests is not done.
- Before opening a PR: `terragrunt hcl fmt --check`, `terragrunt hcl validate`, `terraform fmt -recursive`, `terraform validate`, `tflint`, `checkov`, `terraform test` in each changed module, `conftest verify` on `policy/`, `kubeconform`. A hook runs them again when you call `gh pr create`.
- Keep changes small.

## Standing rules

These are decided and apply to every session. One or two lines each; the detail lives behind the link.

1. **Budget:** the sandbox subscription has a €500 hard limit. Anything that adds running cost states its price with a source and date; nothing runs between sessions without an approved ADR. See [`docs/architecture/14-cost-estimate.md`](docs/architecture/14-cost-estimate.md).
2. **Base Edition is a blueprint:** Base Edition is a small but faithful slice of the full design, and extends to a customer deployment by adding Enterprise Edition components one at a time — never by redesign. See [`docs/architecture/01-overview.md`](docs/architecture/01-overview.md).
3. **Only Base Edition here:** Only Base Edition modules and stacks exist in this repository. Enterprise Edition components live as documentation under `docs/architecture/enterprise-components.md` and as seam tests inside Base Edition modules; they are built per customer requirement. Every resource carries `edition = base`. The guards table is in [`docs/architecture/06-deployment-control.md`](docs/architecture/06-deployment-control.md).
4. **Decisions are the engineer's:** draft each architecture change as an ADR in `docs/adr/` with status `Proposed`, context, options and a recommendation. Never mark one `Accepted`. See [`docs/adr/`](docs/adr/).
5. **One fact in one place:** design in `docs/architecture/`, decisions in `docs/adr/`, review findings in `docs/review/`. Link between files instead of copying text.
6. **Review record:** the SA review is closed. The permanent record is [`docs/review/2026-12-azure-sa-triage.md`](docs/review/2026-12-azure-sa-triage.md); SA-02 spike deferred to phase 1.
7. **ADR discipline:** Accepted ADRs change only by a dated `Revised` line for wording; a changed decision gets a new ADR.

Keep this file short. Domain rules live in `.claude/rules/`, loaded only when Claude touches matching files. A long `CLAUDE.md` gets ignored.

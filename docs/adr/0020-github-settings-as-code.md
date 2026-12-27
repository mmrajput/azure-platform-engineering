# ADR 0020 — GitHub settings and CI identities as code

- **Status:** Accepted
- **Decided by:** Mahmood Rajput, 2026-12-26
- **Applies to:** the platform repository on GitHub: GitHub environments, branch protection, repository security settings.
- **Requirement IDs:** CR-02 (A.8.9 configuration management, A.5.15 access control), OR-03 (change management), FR-02 (scoped CI identities), FR-03 (isolated environments).
- **Relates to:** [11-security.md](../architecture/11-security.md) (OIDC identity table; GitHub repository settings: "will be managed as code with the Terraform GitHub provider in phase 1b"), [02-subscription-model.md](../architecture/02-subscription-model.md), [ADR 0019](0019-global-state-and-plan-access.md), threat model TM-16 and TM-46.

## Decision

GitHub repository settings are managed with the Terraform GitHub provider, in a new persistent stack `terraform/live/_global/github` that uses a plain module `terraform/modules/github-repo`. The stack keeps its state in `tfstate-global` ([ADR 0019](0019-global-state-and-plan-access.md)). The engineer applies it locally with a fine-grained token (repository Administration and Environments write) that is never stored in the repository.

The stack manages the GitHub environments with their deployment branch rules, branch protection on `main`, and the security settings the provider supports. Settings the pinned provider cannot manage (check release immutability and Copilot Autofix first) stay manual and are listed in `11-security.md`.

The reason is that two halves of one control belong together. Every OIDC federated credential trusts a GitHub environment by name, and the environment's branch rule decides who can reach it. The design has 12 environments (`plan-`, `apply-` and `destroy-` for hub, dev and prod, plus `integration-tests`, `release-images` and `leftover-resources`). `apply-*` and `destroy-*` must allow only `main`, or a pull request branch could get an apply token. GitHub creates an environment on first use without that rule, so implicit creation is not safe. Keeping the credentials and the environments in Terraform, reviewed together, makes the control auditable (CR-02 A.8.9).

Claude Code cannot change GitHub settings (`gh api` and `gh secret` are denied), so the engineer applies the stack.

Each environment has two CI identities, created in `_global/foundation`, one for plans and one for changes:

| Identity | GitHub environments | Azure role | Scope |
| --- | --- | --- | --- |
| `mi-ci-hub`, `mi-ci-dev`, `mi-ci-prod` | `apply-<env>`, `destroy-<env>` | Contributor | `rg-<env>-*` |
| `mi-ci-hub-plan`, `mi-ci-dev-plan`, `mi-ci-prod-plan` | `plan-<env>` | Reader, plus Storage Blob Data Reader on `tfstate-<env>` | `rg-<env>-*` |

The identity table in `11-security.md` read "Contributor (apply/destroy) · Reader (plan)" for one identity per environment. Azure roles belong to the identity and not to the federated credential, so a job that signed in through `plan-dev` held Contributor as well. Plan jobs run for pull requests from branches of the repository, so a PR branch could have changed dev. With separate identities, a plan can never change anything, whatever the workflow does. `mi-ci-integration`, `mi-ci-release` and `mi-ci-leftover` are unchanged, so foundation creates nine CI identities in phase 1b.

Plan jobs run `terraform plan -lock=false`. A normal plan locks the state with a lease on the state blob, which needs write access that a Reader identity does not have. A plan writes no state, so skipping the lock is safe. Applies keep the lock. Plan identities have no role on `tfstate-global`, because [ADR 0019](0019-global-state-and-plan-access.md) keeps `_global` out of CI plans.

## Consequences

- New module `terraform/modules/github-repo` with tests, and new stack `terraform/live/_global/github`, listed in `_global/env.hcl`.
- The environment names are defined once in `_global/env.hcl` and read by both `foundation` (federated credentials) and `github` (environments).
- The engineer imports the existing settings into state on the first apply. `scripts/setup-branch-protection.sh` is removed once the stack owns branch protection.
- `05-iac-terragrunt.md` lists four `_global` stacks, and `bootstrap.md` adds the step after B6.
- `_global/foundation` creates the three plan identities, their federated credentials (`plan-hub`, `plan-dev`, `plan-prod`) and role assignments. `11-security.md` replaces the identity table and the counts in its text; `02-subscription-model.md` states that plan and apply identities are separate.
- The `terraform` workflow passes `-lock=false` to plan jobs and uses the `*-plan` identity for `plan-*` environments. The deployment workflow diagrams show the plan identities.
- Module tests assert that every plan identity has only Reader-type roles and no Contributor, Owner or User Access Administrator.
- The "no rule requires a pull request" accepted risk (2026-12-24) is unchanged. The stack writes the current rules and does not tighten them.

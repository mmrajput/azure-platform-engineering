# ADR 0020 — GitHub repository settings as code

- **Status:** Proposed
- **Decided by:**
- **Applies to:** the platform repository on GitHub: GitHub environments, branch protection, repository security settings.
- **Requirement IDs:** CR-02 (A.8.9 configuration management), OR-03 (change management), FR-02 (scoped CI identities).
- **Relates to:** [11-security.md](../architecture/11-security.md) (GitHub repository settings: "will be managed as code with the Terraform GitHub provider in phase 1b"), [ADR 0019](0019-global-state-and-plan-access.md), threat model TM-16 and TM-46.

## Decision

GitHub repository settings are managed with the Terraform GitHub provider, in a new persistent stack `terraform/live/_global/github` that uses a plain module `terraform/modules/github-repo`. The stack keeps its state in `tfstate-global` ([ADR 0019](0019-global-state-and-plan-access.md)). The engineer applies it locally with a fine-grained token (repository Administration and Environments write) that is never stored in the repository.

The stack manages the GitHub environments with their deployment branch rules, branch protection on `main`, and the security settings the provider supports. Settings the pinned provider cannot manage (check release immutability and Copilot Autofix first) stay manual and are listed in `11-security.md`.

The reason is that two halves of one control belong together. Every OIDC federated credential trusts a GitHub environment by name, and the environment's branch rule decides who can reach it. The design has 12 environments (`plan-`, `apply-` and `destroy-` for hub, dev and prod, plus `integration-tests`, `release-images` and `leftover-resources`). `apply-*` and `destroy-*` must allow only `main`, or a pull request branch could get an apply token. GitHub creates an environment on first use without that rule, so implicit creation is not safe. Keeping the credentials and the environments in Terraform, reviewed together, makes the control auditable (CR-02 A.8.9).

Claude Code cannot change GitHub settings (`gh api` and `gh secret` are denied), so the engineer applies the stack.

## Consequences

- New module `terraform/modules/github-repo` with tests, and new stack `terraform/live/_global/github`, listed in `_global/env.hcl`.
- The environment names are defined once in `_global/env.hcl` and read by both `foundation` (federated credentials) and `github` (environments).
- The engineer imports the existing settings into state on the first apply. `scripts/setup-branch-protection.sh` is removed once the stack owns branch protection.
- `05-iac-terragrunt.md` lists four `_global` stacks, and `bootstrap.md` adds the step after B6.
- The "no rule requires a pull request" accepted risk (2026-12-24) is unchanged. The stack writes the current rules and does not tighten them.

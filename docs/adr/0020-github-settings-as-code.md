# ADR 0020 — GitHub repository settings as code

- **Status:** Proposed
- **Decided by:**
- **Drafted by:** Claude, 2026-12-24 (phase 1b planning, Feature AB#52)
- **Applies to:** the platform repository on GitHub: GitHub environments, branch protection, repository security settings.
- **Requirement IDs:** CR-02 (A.8.9 configuration management), OR-03 (change management), FR-02 (scoped CI identities).
- **Relates to:** [11-security.md](../architecture/11-security.md) (GitHub repository settings: "will be managed as code with the Terraform GitHub provider in phase 1b"), [ADR 0019](0019-global-state-and-plan-access.md), threat model TM-16 and TM-46.

## Context

GitHub settings were set by hand on 2026-12-09. Branch protection comes from `scripts/setup-branch-protection.sh`. `11-security.md` plans to manage them with the Terraform GitHub provider in phase 1b, but no document says which stack holds them or which credential applies them.

Phase 1b adds a concrete need. Every OIDC federated credential names a GitHub environment (`plan-hub`, `apply-hub`, `destroy-hub`, the same for dev and prod, plus `integration-tests`, `release-images`, `leftover-resources`): 13 environments. `apply-*` and `destroy-*` must allow only `main` as a deployment branch, or a pull request branch could get an apply token. GitHub creates an environment on first use, but without the branch rule, so creating environments implicitly is not safe.

Claude Code cannot change GitHub settings (`gh api` and `gh secret` are denied), so the engineer applies any option.

## Options

### A. Terraform GitHub provider in a new `_global/github` stack

A plain module `terraform/modules/github-repo` manages the environments with their deployment branch rules, branch protection on `main`, and the security settings the provider supports. The stack lives in `_global` (persistent, `prevent_destroy`), keeps its state in the `_global` container, and is applied by the engineer with a fine-grained token (repository Administration and Environments write) that is never stored in the repository.

- For: one toolchain; settings are reviewed in PRs and drift shows in `plan`; the environment list sits in code next to the federated credentials that use it.
- Against: a fourth `_global` stack (the docs name three); one more provider to pin; a high-privilege token on the engineer's machine for each apply. Some settings may not be supported by the provider (for example release immutability and Copilot Autofix: verify against the pinned provider version) and stay manual, listed in `11-security.md`.

### B. Extend the script

Turn `setup-branch-protection.sh` into `scripts/github/configure.sh`, which creates the environments and branch rules idempotently with `gh api`, plus a `--check` mode that reports differences.

- For: no new stack or provider; small.
- Against: imperative; drift is found only when someone runs `--check`; the environment list is duplicated between the script and the federated credentials in foundation.

### C. Manual, with a checklist in `11-security.md`

- Against: 13 environments with branch rules by hand, and no way to see drift. Rejected.

## Recommendation

**Option A.** The OIDC subjects and the GitHub environments are two halves of one control: the federated credential trusts an environment, and the environment's branch rule decides who can reach it. Keeping both in Terraform, reviewed together, is what makes the control auditable (CR-02 A.8.9). Settings the provider cannot manage stay in the manual list.

## Consequences (if A is accepted)

- New module `terraform/modules/github-repo` with tests, and new stack `terraform/live/_global/github`, listed in `_global/env.hcl`.
- The environment names are defined once in `_global/env.hcl` and read by both `foundation` (federated credentials) and `github` (environments).
- The existing settings are imported into state by the engineer on the first apply. `setup-branch-protection.sh` is removed once the stack owns branch protection.
- `05-iac-terragrunt.md` lists four `_global` stacks; `bootstrap.md` adds the step after B6.
- The "no rule requires a pull request" accepted risk (2026-12-24) is unchanged. The stack writes the current rules, it does not tighten them.

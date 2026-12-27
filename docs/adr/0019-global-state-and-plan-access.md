# ADR 0019 — State container and plan access for the `_global` stacks

- **Status:** Accepted
- **Decided by:** Mahmood Rajput, 2026-12-26
- **Applies to:** `terraform/bootstrap/` (state containers and its own backend), `terraform/live/_global/env.hcl`, the `terraform` CI workflow.
- **Requirement IDs:** CR-02 (A.5.15 access control, A.8.9 configuration management), OR-03 (change management), CON-04 (one engineer).
- **Relates to:** [02-subscription-model.md](../architecture/02-subscription-model.md), [05-iac-terragrunt.md](../architecture/05-iac-terragrunt.md), [bootstrap.md](../architecture/bootstrap.md), [11-security.md](../architecture/11-security.md), `.claude/rules/governance.md`.

## Decision

The `_global` stacks (`foundation`, `monitoring`, `governance`) keep their state in a new container, **`tfstate-global`**, in the existing state account `sttfstatep6k1gb`. Only the engineer may write to it. The state of `terraform/bootstrap/` moves into the same container (key `bootstrap/terraform.tfstate`).

The reason is that this state holds every role assignment, federated credential and policy in the platform, and the state of the state account itself. Whoever can write it can change who may deploy. The hub, dev and prod CI identities each get write access to their own container, so none of them may share one with `_global` or bootstrap.

CI does not plan the `_global` stacks. The engineer plans and applies them locally and pastes the plan summary (resource counts, any replace or destroy) into the PR description. CI still runs format, validate, TFLint, Checkov, the module tests and Conftest on `_global` changes. The docs that say CI plans `_global` with a read-only identity are corrected, because no such identity exists.

## Consequences

- `terraform/bootstrap` adds `tfstate-global` with the engineer's Storage Blob Data Contributor role. The engineer applies it in one run with container soft delete for all containers (AB#57).
- Bootstrap's `backend.tf` changes `container_name` to `tfstate-global`, then the engineer runs `terraform init -migrate-state`. After that, `tfstate-hub` holds only hub stacks. The engineer checks the old `bootstrap/terraform.tfstate` blob in `tfstate-hub` and removes it.
- `_global/env.hcl` sets `state_container = "tfstate-global"` and reads `ARM_STATE_ACCOUNT_GLOBAL` and `ARM_SUBSCRIPTION_ID_GLOBAL`.
- `bootstrap.md` (B4 and B5), `05-iac-terragrunt.md`, `02-subscription-model.md` and `.claude/rules/governance.md` change to four containers and "the engineer plans `_global` locally".- The PR template gets a "Local plan summary" section for PRs that touch `terraform/live/_global/`.

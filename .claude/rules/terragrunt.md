---
glob: "terraform/live/**/*.hcl"
---

# Terragrunt rules

- Every stack includes `root.hcl` via an `include` block — never copy the backend or provider.
- Cross-stack values come only from `dependency` blocks with `mock_outputs` for plan. Never use `terraform_remote_state`.
- `mock_outputs` are allowed for `validate` and `plan` only — never for `apply` or `destroy`.
- Include `hub-provider.hcl` only in units that create resources in the hub (`hub/network`, `dev/network`, `prod/network`).
- Environment values (subscription, region, sizing, edition) belong in `env.hcl`, never inside a stack's `terragrunt.hcl`.
- Every stack carries the standard `exclude` block that reads `include.root.locals.enabled` from the deployment list in `env.hcl`. A stack not listed in `env.hcl.stacks` must not plan or apply.
- Sizing comes from `env.hcl.settings`, never from editing a stack directly.
- Enterprise Edition components get no stack folders. Only stacks listed in `env.hcl.stacks` exist.
- Whether a stack is deployed is decided only in the deployment list. Removing a stack from the list requires destroying it in the same PR.
- `terragrunt run --all plan` is allowed. `run --all apply` and `run --all destroy` run only through CI workflows.

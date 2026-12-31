---
glob: ["terraform/live/_global/**", "terraform/modules/governance/**", "terraform/modules/foundation/**"]
---

# Persistent layer and governance rules

- `_global` stacks (`foundation`, `governance`, `monitoring`, `github`) get `prevent_destroy = true` from the flag in `_global/env.hcl`. The engineer plans and applies them locally; CI never plans or applies them and runs only the static checks and module tests (ADR 0019).
- Never destroy `_global` stacks without an explicit engineer decision. `terragrunt run --all destroy` from `terraform/live` stops at them by design.
- Every policy rule in `terraform/modules/governance/` must have a matching Conftest rule in `policy/` with the same `edition` condition. A policy without a Conftest test is not done.
- The Log Analytics workspace lives in `_global/monitoring` and is persistent. Every Azure resource module passes its workspace ID in from a dependency — never hardcode it.
- The three Key Vaults (hub, dev, prod) carry 90-day soft delete and purge protection. Never remove those settings.
- OIDC identities in `_global/foundation` have rights only on their environment's resource groups (`rg-hub-*`, `rg-dev-*`, `rg-prod-*`). Never assign roles at subscription scope.
- `sp-claude-reader` is a Reader + Cost Management Reader identity scoped to individual resource groups only. No data-plane roles.

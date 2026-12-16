---
glob: "terraform/**/*.tf"
---

# Terraform rules

- Read `terraform/modules/network` before writing any new module — all module interfaces follow that pattern.
- Pin every provider version; always commit `.terraform.lock.hcl`.
- Tag every resource: `env`, `owner`, `cost-center`, `edition`. No exceptions.
- No public IPs on NICs. All PaaS services behind private endpoints.
- Every module takes `subscription_id` as a variable; every resource name includes its environment.
- Every Azure resource module creates a diagnostic setting pointing at the Log Analytics workspace ID passed in from a `_global/monitoring` dependency.
- Modules in `terraform/modules/` are plain Terraform only — no Terragrunt inside them.
- Every module ships with tests in `tests/` using `terraform test` with plan-only mock providers. A module change without matching tests is not done.
- Enterprise Edition components get no module folders in this repository. Every resource carries `edition = "base"`.

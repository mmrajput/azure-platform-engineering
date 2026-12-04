# Testing Infrastructure Code

Infrastructure code is tested at two levels. **Modules** are plain Terraform and are tested with `terraform test`. The **composed result**, the plan Terragrunt builds from a module, `env.hcl` and the profile, is tested with policy checks on the plan. Terragrunt has no test framework of its own and does not need one.

The goal is to find mistakes before an apply. AKS clusters take 10 to 20 minutes to create, and Enterprise components such as a firewall or VPN Gateway up to 45, so a mistake found by a test costs seconds while the same mistake found by apply costs half an hour and a half-built stack.

## Test levels

| Level | Tool | Runs when | Azure cost | Catches |
| --- | --- | --- | --- | --- |
| Static checks | `terragrunt hcl fmt --check`, `terragrunt hcl validate`, `terraform fmt`, `validate`, `tflint`, `checkov` | Every PR | None | Syntax, bad provider arguments, known insecure settings |
| Module unit tests | `terraform test`, `command = plan`, mock provider | Every PR touching `terraform/modules/` | None | Mistakes in our own logic: loops, conditionals, naming, defaults, validation rules |
| Plan policy tests | Conftest (OPA) on the plan JSON of each changed stack | Every PR touching `terraform/live/` or `policy/` | None | Wrong composition, e.g. a public PostgreSQL server, a missing tag, a public IP on a NIC |
| Wiring checks | `check-units.sh`, `terragrunt dag graph` | Every PR touching `terraform/live/` | None | Broken dependencies, typos and unsafe changes in deployment lists |
| Integration tests | `terraform test`, `command = apply`, in a throwaway resource group | When a module version is tagged | Small; resources live for minutes | What only Azure reveals: SKU or zone not available in the region, quota limits, API conflicts |
| Smoke tests | `scripts/smoke/<env>.sh`, on the hub runner | After every apply | None extra | A deployment that applied but does not work |
| Drift check | `terragrunt run --all plan -detailed-exitcode` | In the `down` workflow before every teardown, and in the apply workflow before every apply | None | Changes made outside Terraform during the session |
| Load test | k6 against the reference workload in dev | On demand, from phase 6 | Session time only | Autoscaling (HPA, KEDA, cluster autoscaler) and SLOs under load |

Everything that costs nothing runs on every PR. Integration tests cost money and time, so they run only when a module is frozen and tagged, which is the point where the module-versioning rule says a new version becomes available to other environments. A nightly drift check would only report that the environments are gone, so drift is checked while they exist.

## Module unit tests

Every module carries a `tests/` folder. Tests use `command = plan` and a mock provider, so they need no Azure login and run in seconds.

```text
terraform/modules/network/
├── main.tf  variables.tf  outputs.tf  versions.tf
├── tests/                      # unit tests: plan only, mock provider, every PR
│   └── network.tftest.hcl
└── tests-integration/          # real apply in a throwaway resource group, on module tag only
    └── network.tftest.hcl
```

```hcl
# terraform/modules/network/tests/network.tftest.hcl
# Runs with `terraform test` inside the module. No Azure login needed:
# the mock provider fakes every API call.

mock_provider "azurerm" {}

variables {
  env                 = "dev"
  location            = "westeurope"
  resource_group_name = "rg-dev-network"
  address_space       = "10.0.16.0/20"
  subnets = {
    aks  = { cidr = "10.0.16.0/22" }
    data = { cidr = "10.0.20.0/24" }
    agc  = { cidr = "10.0.21.0/24" }
  }
  outbound_type = "userAssignedNATGateway"
  tags = { env = "dev", owner = "platform", cost-center = "portfolio", profile = "demo" }
}

run "every_subnet_has_an_nsg" {
  command = plan
  assert {
    condition     = length(azurerm_subnet_network_security_group_association.this) == length(var.subnets)
    error_message = "Every subnet must be associated with an NSG."
  }
}

run "names_include_environment" {
  command = plan
  assert {
    condition     = startswith(azurerm_virtual_network.this.name, "vnet-dev-")
    error_message = "Resource names must include the environment."
  }
}

# Conditional resources are tested in both states.
# The module supports the Enterprise firewall path, so both values are tested.
run "no_nat_gateway_when_firewall_handles_egress" {
  command = plan
  variables {
    outbound_type       = "userDefinedRouting"
    firewall_private_ip = "10.0.1.4"
  }
  assert {
    condition     = length(azurerm_nat_gateway.this) == 0
    error_message = "No NAT Gateway may be created when the firewall handles egress."
  }
}

# Every validation rule gets a test that proves it rejects bad input.
run "rejects_subnet_outside_vnet" {
  command = plan
  variables {
    subnets = { bad = { cidr = "10.99.0.0/24" } }
  }
  expect_failures = [var.subnets]
}

# Application Gateway for Containers supports a /24 subnet only.
run "rejects_agc_subnet_not_24" {
  command = plan
  variables {
    subnets = { agc = { cidr = "10.0.20.0/23" } }
  }
  expect_failures = [var.subnets]
}
```

**Definition of done for a module:**

- every validation rule has a test that proves it rejects bad input
- every conditional resource is tested both present and absent
- every input that differs between Demo and the documented Enterprise sizing is tested with both values, so the Enterprise path stays valid code
- computed names and tags are asserted

The network module is the first module written and the pattern every later module copies, so its tests are reviewed as closely as its code and set the standard for all later modules.

### Enterprise modules

[ADR 0001](../adr/0001-enterprise-modules-in-repo.md) keeps an `Azure Firewall`, `DDoS Protection`, `VPN Gateway`, `DNS Private Resolver`, `Front Door` and the other Enterprise components in `terraform/modules/` even though none are deployed to this subscription. They carry the same `tests/` folder shape as a Demo module — `command = plan` with `mock_provider "azurerm" {}` — and the same definition-of-done list applies. Fixtures tag the resources `profile = enterprise` so the Enterprise-only Conftest rules are exercised; the Demo plan-policy guard in `policy/profile.rego` (below) only runs against stack plans from `terraform/live/`, so it never fires on the module's own unit tests. The modules never get a `tests-integration/` run in this project, because that would require an Enterprise apply to Azure; the docs say "validated, never deployed" (see [ADR 0001](../adr/0001-enterprise-modules-in-repo.md)).

## Plan policy tests

Unit tests check a module on its own. Plan policy tests check what Terragrunt actually builds for one environment and profile. For each changed stack, CI produces the plan as JSON and runs Conftest against the rules in `policy/`:

```bash
# Run by CI in each changed stack folder
terragrunt plan -out=tfplan
terragrunt show -json tfplan > plan.json
conftest test plan.json --policy "$(git rev-parse --show-toplevel)/policy"
```

```rego
# policy/postgres.rego
package main

# Prod-grade rules apply only to the Enterprise profile. The demo's prod is a
# promotion target and runs on Burstable, which cannot be zone-redundant. The
# rule and its tests stay, so the Enterprise design is checked, not just described.
deny contains msg if {
  rc := input.resource_changes[_]
  rc.type == "azurerm_postgresql_flexible_server"
  rc.change.after.tags.env == "prod"
  rc.change.after.tags.profile == "enterprise"
  not zone_redundant(rc.change.after)
  msg := sprintf("%s: enterprise prod PostgreSQL must be zone-redundant", [rc.address])
}

# A missing high_availability block counts as not zone-redundant.
zone_redundant(after) if {
  ha := object.get(after, "high_availability", [])
  count(ha) > 0
  ha[0].mode == "ZoneRedundant"
}
```

```rego
# policy/tags.rego
package main

required_tags := {"env", "owner", "cost-center", "profile"}

deny contains msg if {
  rc := input.resource_changes[_]
  rc.change.actions[_] == "create"
  tags := object.get(rc.change.after, "tags", null)
  tags != null
  missing := required_tags - {k | tags[k]}
  count(missing) > 0
  msg := sprintf("%s: missing tags %v", [rc.address, missing])
}
```

```rego
# policy/profile.rego
# Guard 3 of ADR 0001 — no Demo plan may contain a resource tagged
# profile = enterprise, regardless of which stack produced it.
package main

deny contains msg if {
  rc := input.resource_changes[_]
  tags := object.get(rc.change.after, "tags", {})
  tags.profile == "enterprise"
  msg := sprintf("%s: Demo plan contains a resource tagged profile=enterprise", [rc.address])
}
```

Each rule has a `conftest verify` test with sample plans in `policy/testdata/`, including one where the block a rule reads is missing entirely, so a rule that silently never fires is caught.

The same rule is checked at three points, each earlier and cheaper than the next:

| Point | Tool | When it stops a bad change |
| --- | --- | --- |
| Code | Checkov | On the PR, from the source |
| Plan | Conftest | On the PR, from the plan Terragrunt actually built |
| Azure | Azure Policy | At apply, after the wait; the last line, and the only one that also stops changes made outside Terraform |

Each rule in the Azure Policy table in [Governance](04-governance-enterprise-layer.md) gets a matching Conftest rule where the plan contains enough information to check it, with the same `profile` condition.

Plans built with mock outputs are still checked, but rules only judge attributes the stack sets itself. A rule never fails because a mocked upstream ID looks wrong.

## Integration tests

When a module version is tagged, CI runs `tests-integration/` with `command = apply` against a dedicated resource group, `rg-ci-test`, created once in `_global/foundation`. `terraform test` destroys everything it created at the end of the run.

- A separate OIDC identity is used, with Contributor on `rg-ci-test` only.
- The run is limited to the region and SKUs of the demo profile, to keep cost down.
- A scheduled cleanup deletes anything in `rg-ci-test` older than two hours, in case a run was cancelled before its own destroy.
- A module version is tagged only when its integration tests pass.

## Smoke tests after apply

An apply that succeeds can still produce a platform that does not work. After every apply the workflow runs `scripts/smoke/<env>.sh` on the hub runner, which is the only place with a path to the private endpoints:

| Check | How |
| --- | --- |
| Private endpoints resolve to private IPs | `nslookup` from a short-lived pod in the cluster, for PostgreSQL, Key Vault and Blob |
| AKS API is private | `az aks show` reports a private cluster and no public FQDN |
| Workload reachable over HTTPS | `curl` returns 200 with a valid certificate: through the Application Gateway for Containers frontend |
| GitOps healthy | All ArgoCD applications are `Synced` and `Healthy` |
| Egress forced | A test pod cannot reach the internet except through the NAT Gateway |

A failing smoke test fails the workflow and raises an alert. It does not roll back automatically; the engineer decides.

## What not to test

Test our own logic, not the provider's. A test that `azurerm_resource_group` sets the name it was given only proves the provider works. Good tests cover what can actually go wrong in our code: computed names, `for_each` and `count` logic, conditional resources, Demo and Enterprise inputs and validation rules. One test file per module with a handful of runs is enough.

**Interview answer:** "How do you test infrastructure code?" In layers, cheapest first. Module logic is tested with `terraform test` against a mock provider on every PR, with no Azure cost. The composed plan for each environment is checked with Conftest against the same rules Azure Policy enforces, so a non-compliant change fails the PR instead of the apply. Real Azure integration tests run only when a module version is tagged, in a throwaway resource group. After every apply, smoke tests confirm the platform actually works, and a drift plan runs before every teardown.

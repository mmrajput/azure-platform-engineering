# Testing Infrastructure Code

*Owner: Mahmood Rajput · Status: planned · ADRs: [0001](../adr/0001-base-and-enterprise-editions.md)*

Infrastructure code is tested in layers — `terraform test` on modules, Conftest on composed plans, integration applies in a throwaway resource group, and smoke checks after every deploy — so a mistake costs seconds at test time rather than a half-built stack at apply time.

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
  location            = "swedencentral"
  resource_group_name = "rg-dev-network"
  address_space       = "10.0.16.0/20"
  subnets = {
    aks  = { cidr = "10.0.16.0/22" }
    data = { cidr = "10.0.20.0/24" }
    agc  = { cidr = "10.0.21.0/24" }
  }
  outbound_type = "userAssignedNATGateway"
  tags = { env = "dev", edition = "base", owner = "platform", cost-center = "platform" }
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

# Seam test: Base Edition values — NAT Gateway is present, no Firewall.
run "nat_gateway_present_in_base_edition" {
  command = plan
  variables {
    outbound_type       = "userAssignedNATGateway"
    firewall_private_ip = null
  }
  assert {
    condition     = length(azurerm_nat_gateway.this) == 1
    error_message = "NAT Gateway must be created in Base Edition."
  }
}

# Seam test: Enterprise Edition values — inputs are accepted and NAT Gateway
# is omitted. Proves the seam exists; the Firewall module is not built here.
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

# Seam test: all Enterprise Edition subnet reservations exist in Base Edition.
run "reserved_subnets_exist" {
  command = plan
  assert {
    condition     = contains(keys(azurerm_subnet.this), "AzureFirewallSubnet")
    error_message = "AzureFirewallSubnet must be reserved in Base Edition (creation-time-fixed, /26 minimum, costs nothing)."
  }
  assert {
    condition     = contains(keys(azurerm_subnet.this), "AzureFirewallManagementSubnet")
    error_message = "AzureFirewallManagementSubnet must be reserved in Base Edition."
  }
  assert {
    condition     = contains(keys(azurerm_subnet.this), "GatewaySubnet")
    error_message = "GatewaySubnet must be reserved in Base Edition (creation-time-fixed, costs nothing)."
  }
  assert {
    condition     = contains(keys(azurerm_subnet.this), "snet-resolver-inbound")
    error_message = "snet-resolver-inbound must be reserved in Base Edition."
  }
  assert {
    condition     = contains(keys(azurerm_subnet.this), "snet-resolver-outbound")
    error_message = "snet-resolver-outbound must be reserved in Base Edition."
  }
}

# Seam test: ddos_protection_plan_id input is accepted.
run "ddos_protection_plan_id_accepted" {
  command = plan
  variables {
    ddos_protection_plan_id = "/subscriptions/00000000/resourceGroups/rg/providers/Microsoft.Network/ddosProtectionPlans/ddos-plan"
  }
  assert {
    condition     = var.ddos_protection_plan_id != null
    error_message = "ddos_protection_plan_id input must be accepted by the module."
  }
}

# Seam test: origin_lock inputs are accepted (for Front Door Premium plug-in).
run "origin_lock_inputs_accepted" {
  command = plan
  variables {
    origin_lock_header_value = "some-fdid"
    origin_lock_nsg_enabled  = true
  }
  assert {
    condition     = var.origin_lock_header_value == "some-fdid"
    error_message = "origin_lock inputs must be accepted by the module."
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

# Upgrade-value test: Enterprise Edition values (zones = [1,2,3]) plan cleanly.
run "three_zone_values_accepted" {
  command = plan
  variables {
    zones = [1, 2, 3]
  }
  assert {
    condition     = var.zones == [1, 2, 3]
    error_message = "Enterprise Edition zone values must plan cleanly in the Base Edition module."
  }
}
```

**Definition of done for a module** (see [ADR 0001](../adr/0001-base-and-enterprise-editions.md) point 10):

- every validation rule has a test that proves it rejects bad input
- every conditional resource is tested both present and absent
- **seam tests** — each Base Edition module ships tests for every seam an Enterprise Edition component needs:
  - subnet reservations (`AzureFirewallSubnet`, `AzureFirewallManagementSubnet`, `GatewaySubnet`, `snet-resolver-inbound`, `snet-resolver-outbound`)
  - `outbound_type` and `firewall_private_ip` inputs (Base Edition and Enterprise Edition values)
  - `origin_lock` inputs on the ingress module (`X-Azure-FDID` ACL, `AzureFrontDoor.Backend` NSG rule), empty by default
  - `ddos_protection_plan_id` input
  - `flow_log` input (null and non-null)
  - `cmk_key_id` / `disk_encryption_set_id` inputs (null and non-null) on PostgreSQL, Storage and AKS modules
  - `georeplications = []` input on ACR module
  - per-environment `subscription_id`, `state_account` and `state_container` variables
  - `seam_hub_provider.tftest.hcl` on the network module: mocks the default `azurerm` provider and the `hub` alias, and proves the plan is valid with a hub provider that is separate from the default one (hub-side peering and DNS zone links use `azurerm.hub`)
    - Because the module declares `configuration_aliases = [azurerm.hub]`, `terraform validate` run directly in the module folder fails: no hub provider is configured there. `terraform test` with a mocked hub provider passes. The CI and `pre-pr` checks must allow for this when the network module is added, for example by validating the module through its test or through the Terragrunt unit that generates the provider.
  - `alb_id` on the `argocd-registration` module (planned, phase 3): a plan with `alb_id = null` has no `alb_id` annotation, and a plan with a value has it
- **Edition-tag rule for seam tests (SA-37):** when a seam test passes Enterprise Edition variable values (e.g. `outbound_type = "userDefinedRouting"`, `zones = [1,2,3]`, `cmk_key_id = "<id>"`), it must still assert that every resource the module creates carries `edition = "base"`. The module IS a Base Edition module regardless of which settings are passed; the Conftest `edition.rego` rule (Guard 3 of ADR 0001) must pass under both configurations. Add this assertion to every seam test run that uses Enterprise Edition values:
  ```hcl
  assert {
    condition     = alltrue([for r in values(azurerm_resource_group.this) : r.tags["edition"] == "base"])
    error_message = "All resources must carry edition = base in a Base Edition module, even with Enterprise Edition variable values."
  }
  ```
- **upgrade-value tests** — each module is tested with its Base Edition values **and** with its Enterprise Edition values (e.g. `zones = [1,2,3]`, `account_replication_type = "ZRS"`, an HA-capable PostgreSQL SKU), so the upgrade path is proven at plan time without any Enterprise Edition module
- computed names and tags are asserted

The network module is the first module written and the pattern every later module copies, so its tests are reviewed as closely as its code and set the standard for all later modules.

Seam tests prove that Enterprise Edition components can be added without redesigning Base Edition modules; integration risks are documented in [ADR 0001](../adr/0001-base-and-enterprise-editions.md).

## Plan policy tests

For each changed stack, CI produces the plan as JSON and runs Conftest against the rules in `policy/`:

```bash
# Run by CI in each changed stack folder
terragrunt plan -out=tfplan
terragrunt show -json tfplan > plan.json
conftest test plan.json --policy "$(git rev-parse --show-toplevel)/policy"
```

```rego
# policy/postgres.rego
package main

# Prod rule (ADR 0021): Base Edition prod PostgreSQL is General Purpose with
# zone-redundant HA, so a prod server that is not zone-redundant, for example
# a Burstable one, is a violation. Dev (env = "dev") never matches.
deny contains msg if {
  rc := input.resource_changes[_]
  rc.type == "azurerm_postgresql_flexible_server"
  rc.change.after.tags.env == "prod"
  rc.change.after.tags.edition == "base"
  not zone_redundant(rc.change.after)
  msg := sprintf("%s: prod PostgreSQL must be zone-redundant (ADR 0021)", [rc.address])
}

# A missing high_availability block counts as not zone-redundant.
zone_redundant(after) if {
  ha := object.get(after, "high_availability", [])
  count(ha) > 0
  ha[0].mode == "ZoneRedundant"
}
```

```rego
# policy/budget_guard.rego
# Mirrors the two Azure Policy assignments from ADR 0021, because Azure Policy
# excluded scopes do not show in the compliance view. The budget guard denies
# General Purpose with zone-redundant HA everywhere except rg-prod-postgres,
# and rg-prod-postgres allows only GP_Standard_D2ds_v5.
package main

deny contains msg if {
  rc := input.resource_changes[_]
  rc.type == "azurerm_postgresql_flexible_server"
  rc.change.after.resource_group_name != "rg-prod-postgres"
  startswith(rc.change.after.sku_name, "GP_")
  zone_redundant(rc.change.after)
  msg := sprintf("%s: General Purpose with zone-redundant HA is allowed only in rg-prod-postgres (budget guard, ADR 0021)", [rc.address])
}

deny contains msg if {
  rc := input.resource_changes[_]
  rc.type == "azurerm_postgresql_flexible_server"
  rc.change.after.resource_group_name == "rg-prod-postgres"
  rc.change.after.sku_name != "GP_Standard_D2ds_v5"
  msg := sprintf("%s: rg-prod-postgres allows only GP_Standard_D2ds_v5 (ADR 0021)", [rc.address])
}
```

```rego
# policy/tags.rego
package main

required_tags := {"env", "edition", "owner", "cost-center"}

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
# policy/edition.rego
# Guard 3 of ADR 0001 — every resource in a plan must carry an edition tag
# that matches its stack's edition. In this repository that collapses to
# edition = base for every resource, because only Base Edition stacks exist.
package main

deny contains msg if {
  rc := input.resource_changes[_]
  rc.change.actions[_] == "create"
  tags := object.get(rc.change.after, "tags", {})
  tags.edition != "base"
  msg := sprintf("%s: resource edition tag must be 'base' (only Base Edition stacks exist in this repo)", [rc.address])
}
```

**Two-configuration testdata requirement (SA-42):** `policy/testdata/` must include plan fixtures for both configurations, for every `require-*` rule:

| Fixture file | Configuration | Expected Conftest result |
| --- | --- | --- |
| `policy/testdata/base_plan.json` | Base Edition dev values (`env = "dev"`, `ha_mode = null`, `zones = [1]`, `sku = "B_Standard_B1ms"`) | **No violation** — the prod PostgreSQL rule applies only to `env = "prod"`; Conftest produces no `deny` message |
| `policy/testdata/enterprise_valued_plan.json` | Base Edition prod values and Enterprise Edition variable values in a Base Edition module (`env = "prod"`, `ha_mode = "ZoneRedundant"`, `zones = [1,2,3]`, `sku = "GP_Standard_D2ds_v5"`, `resource_group_name = "rg-prod-postgres"`) | **No violation** — all resources still carry `edition = base`; the PostgreSQL rules pass because the requirements ARE met; Conftest produces no `deny` message |
| `policy/testdata/noncompliant_plan.json` | Four servers: a prod Burstable server, a prod server with `ha_mode = null`, a General Purpose server with zone-redundant HA in `rg-dev-postgres`, and a `GP_Standard_D4ds_v5` server in `rg-prod-postgres` | **Violations expected** — `conftest verify` asserts a `deny` from `policy/postgres.rego` for the first two (a Burstable prod server is now a violation) and from `policy/budget_guard.rego` for the last two |

The `noncompliant_plan.json` fixture proves the rules fire when the requirement is not met; the `enterprise_valued_plan.json` fixture proves they do not false-positive when it IS met; the `base_plan.json` fixture proves the dev path produces no noise. `conftest verify` runs for all three fixtures live in `policy/tests/`.

The same rule is checked at three points, each earlier and cheaper than the next:

| Point | Tool | When it stops a bad change |
| --- | --- | --- |
| Code | Checkov | On the PR, from the source |
| Plan | Conftest | On the PR, from the plan Terragrunt actually built |
| Azure | Azure Policy | At apply, after the wait; the last line, and the only one that also stops changes made outside Terraform |

Each rule in the Azure Policy table in [Governance](04-governance-enterprise-layer.md) gets a matching Conftest rule where the plan contains enough information to check it, with the same `edition` condition.

Plans built with mock outputs are still checked, but rules only judge attributes the stack sets itself. A rule never fails because a mocked upstream ID looks wrong.

## Integration tests

When a module version is tagged, CI runs `tests-integration/` with `command = apply` against a dedicated resource group, `rg-ci-test`, created once in `_global/foundation`. `terraform test` destroys everything it created at the end of the run.

- A separate OIDC identity is used, with Contributor on `rg-ci-test` only.
- The run is limited to the region and SKUs of the Base Edition settings, to keep cost down.
- A scheduled cleanup deletes anything in `rg-ci-test` older than two hours, in case a run was canceled before its own destroy.
- A module version is tagged only when its integration tests pass.

## Smoke tests after apply

After every apply, `scripts/smoke/<env>.sh` runs on the hub runner — the only host with a path to the private endpoints:

| Check | How |
| --- | --- |
| Private endpoints resolve to private IPs | `nslookup` from a short-lived pod in the cluster, for PostgreSQL, Key Vault and Blob |
| AKS API is private | `az aks show` reports a private cluster and no public FQDN |
| Workload reachable over HTTPS | `curl` returns 200 with a valid certificate: through the Application Gateway for Containers frontend |
| GitOps healthy | All ArgoCD applications are `Synced` and `Healthy` |
| Egress forced | A test pod cannot reach the internet except through the NAT Gateway |

A failing smoke test fails the workflow and raises an alert. It does not roll back automatically; the engineer decides.

## What not to test

Test our own logic, not the provider's — a test that `azurerm_resource_group` sets the name it was given only proves the provider works. Good tests cover computed names, `for_each` and `count` logic, conditional resources, seam inputs and validation rules. One test file per module with a handful of runs is enough.

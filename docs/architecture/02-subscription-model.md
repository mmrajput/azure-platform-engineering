# Subscription Model

*Owner: Mahmood Rajput · Status: planned · ADRs: [0001](../adr/0001-base-and-enterprise-editions.md)*

| Layer | Base Edition | Enterprise Edition |
| --- | --- | --- |
| Subscriptions | One subscription. Each environment (hub, dev, prod) is a set of resource groups named `rg-<env>-<purpose>`. | One subscription per environment (sub-hub, sub-dev, sub-qa, sub-prod) under the management groups. |
| State | One state account. One container per environment: `tfstate-hub`, `tfstate-dev`, `tfstate-prod`. Each container ACL grants only that environment's pipeline identity. A fourth container, `tfstate-global`, holds the state of the `_global` stacks and of bootstrap; only the engineer can write to it ([ADR 0019](../adr/0019-global-state-and-plan-access.md)). | One state account per environment subscription. `_global` and hub stacks keep their state in sub-hub. Each pipeline identity reads and writes only its own state account. |
| Variables | Every `env.hcl` declares `subscription_id`, `state_account` and `state_container` from per-environment variables (`ARM_SUBSCRIPTION_ID_HUB`, `ARM_SUBSCRIPTION_ID_DEV`, `ARM_SUBSCRIPTION_ID_PROD`; `ARM_STATE_ACCOUNT_HUB`, etc.). In Base Edition every `ARM_SUBSCRIPTION_ID_*` holds the same ID. | Same variables, different values per environment. For an environment unit the move changes only values; `_global/foundation` must be split and a running environment rebuilt (see below). |
| Bootstrap | `docs/architecture/bootstrap.md` covers the single Base Edition state account and containers. | Enterprise Edition playbook adds one `terraform/bootstrap/<env>/` per subscription and a state-container move step. See [Enterprise Components](enterprise-components.md). |

**Why one subscription in Base Edition:** five subscriptions would add cost and setup time without changing what the architecture demonstrates. The layout is ready for Enterprise Edition; it is not deployed here.

**Why the layout is mostly Enterprise Edition-compatible:** for an environment unit, moving to its own subscription changes only the values in its `env.hcl` and the GitHub secrets, because the second provider for hub resources (`azurerm.hub`) is already in place. Two things are more than values: `_global/foundation` must be split into one unit per subscription, and an environment that is already running must be rebuilt, or its resources moved, because changing the value does not move them. See [Enterprise Components](enterprise-components.md) for the playbook and [Infrastructure as Code](05-iac-terragrunt.md) for how `root.hcl` reads those variables.

**Compensating controls in Base Edition:**

| Enterprise Edition control | Base Edition equivalent |
| --- | --- |
| Subscription per environment | Resource groups per environment, named `rg-<env>-<purpose>`, created in the `_global/foundation` stack and never destroyed |
| Rights end at the subscription edge | Two CI identities per environment (`mi-ci-<env>` for apply and destroy, `mi-ci-<env>-plan` for plan, [ADR 0020](../adr/0020-github-settings-as-code.md)), scoped to that environment's resource groups; no CI identity holds subscription-wide rights |
| Prod-specific policy at subscription scope | Same policy initiatives assigned at the prod resource group scope; the scope is a Terraform variable so it can be widened to a subscription later |
| Blast radius | Delete locks on prod data resources; the `block-prod.sh` hook blocks Claude Code commands against prod; prod is applied only through the gated Actions workflow |
| Separate quotas | Not replicated. Shared quotas are an accepted risk in Base Edition |
| Cost per environment | The `env` tag enforced by policy and inherited by AKS node resource groups, plus a per-environment budget in `_global` |

**What Base Edition does not give you:** the engineer's own subscription-wide rights can reach everything, so one wrong command can touch prod. That is the real gap and exactly why enterprises split subscriptions. Everything except `_global` stacks runs through the scoped pipeline identities.

The enterprise layout is in [Overview](01-overview.md). For environment units, moving to it changes values only; `_global/foundation` is split and a running environment is rebuilt, see [ADR 0001](../adr/0001-base-and-enterprise-editions.md) point 9.

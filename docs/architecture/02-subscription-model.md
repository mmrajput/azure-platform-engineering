# Subscription Model

| Layer | Base Edition | Enterprise Edition |
| --- | --- | --- |
| Subscriptions | One subscription. Each environment (hub, dev, prod) is a set of resource groups named `rg-<env>-<purpose>`. | One subscription per environment (sub-hub, sub-dev, sub-qa, sub-prod) under the management groups. |
| State | One state account. One container per environment: `tfstate-hub`, `tfstate-dev`, `tfstate-prod`. Each container ACL grants only that environment's pipeline identity. | One state account per environment subscription. `_global` and hub stacks keep their state in sub-hub. Each pipeline identity reads and writes only its own state account. |
| Variables | Every `env.hcl` declares `subscription_id`, `state_account` and `state_container` from per-environment variables (`ARM_SUBSCRIPTION_ID_HUB`, `ARM_SUBSCRIPTION_ID_DEV`, `ARM_SUBSCRIPTION_ID_PROD`; `ARM_STATE_ACCOUNT_HUB`, etc.). In Base Edition every `ARM_SUBSCRIPTION_ID_*` holds the same ID. | Same variables, different values per environment. The move is a values change, not a code change. |
| Bootstrap | `docs/architecture/bootstrap.md` covers the single Base Edition state account and containers. | Enterprise Edition playbook adds one `terraform/bootstrap/<env>/` per subscription and a state-container move step. See [Enterprise Components](enterprise-components.md). |

**Why one subscription in Base Edition:** Base Edition is a personal portfolio project on a single Azure account. Five subscriptions would add cost and setup time without changing what the architecture demonstrates. The layout is documented and ready for Enterprise Edition, but it is not deployed here.

**Why the layout is already Enterprise Edition-compatible:** the per-environment variable design means moving an environment to its own subscription changes the values in its `env.hcl`, never the code or workflows. Terragrunt composes the backend config and provider config from those variables; no stack reads a hardcoded subscription ID.

**Compensating controls in Base Edition:**

| Enterprise Edition control | Base Edition equivalent |
| --- | --- |
| Subscription per environment | Resource groups per environment, named `rg-<env>-<purpose>`, created in the `_global/foundation` stack and never destroyed |
| Rights end at the subscription edge | One OIDC identity per environment, scoped to that environment's resource groups; no CI identity holds subscription-wide rights |
| Prod-specific policy at subscription scope | Same policy initiatives assigned at the prod resource group scope; the scope is a Terraform variable so it can be widened to a subscription later |
| Blast radius | Delete locks on prod data resources; the `block-prod.sh` hook blocks Claude Code commands against prod; prod is applied only through the gated Actions workflow |
| Separate quotas | Not replicated. Shared quotas are an accepted risk in Base Edition |
| Cost per environment | The `env` tag enforced by policy and inherited by AKS node resource groups, plus a per-environment budget in `_global` |

**What Base Edition does not give you:** the engineer's own subscription-wide rights can reach everything, so one wrong command can touch prod. That is the real gap, and it is exactly why enterprises split subscriptions. The engineer uses those rights only for the `_global` stacks; everything else runs through the scoped pipeline identities.

The enterprise subscription layout is described in [Overview](01-overview.md). Moving to it is a values change, not a code change — by design per [ADR 0001](../adr/0001-base-and-enterprise-editions.md) point 9.

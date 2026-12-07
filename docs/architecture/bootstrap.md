# Bootstrap: first-time manual order

Most of the platform is created from code and destroyed every evening. A handful of objects cannot be, because the tools that build the rest need them first. This file is the one place that records that order.

Read this once before starting phase 1 on a fresh tenant. Later sessions never run it; the persistent layer and the state account survive every teardown.

Related: [IaC with Terragrunt](05-iac-terragrunt.md) for the persistent layer, [Governance](04-governance-enterprise-layer.md) for the state-account policy exemption, [Security](11-security.md) for the licence plan.

## What has to exist before Terragrunt can run

| Thing | Why it is first | Created by |
| --- | --- | --- |
| Azure tenant with an Owner account | Every API call signs in as somebody | Manual (Azure Free sign-up) |
| Two break-glass accounts with permanent Global Administrator | Nothing else may lock the tenant out — the break-glass accounts have no PIM, no Conditional Access, no MFA requirement enforced by policy | Manual, Entra admin centre |
| Azure CLI logged in as the Owner, with the target subscription set | Terraform's `azurerm` provider reads this login | `az login`, `az account set` |
| `ARM_SUBSCRIPTION_ID_HUB`, `ARM_SUBSCRIPTION_ID_DEV`, `ARM_SUBSCRIPTION_ID_PROD` set in the shell (and never committed) | `env.hcl` reads the matching variable; the repo is public. In this project all three point to the same subscription | Manual, `export ARM_SUBSCRIPTION_ID_HUB=…` etc., or direnv `.envrc` outside the repo |
| `AZURE_DEVOPS_ORG` and `AZURE_DEVOPS_EXT_PAT` set in the shell | Claude Code's MCP server reads them; the repo is public | Manual, direnv `.envrc` outside the repo (see [Claude Code Setup](18-claude-code-setup.md)) |
| The Terraform state storage account | Every Terragrunt stack writes its state here | **`terraform/bootstrap/`** (plain Terraform, local state, applied once by the engineer) |
| `_global/foundation` applied | Every later stack reads resource groups, OIDC identities and budgets from it | Terragrunt, by the engineer |
| `_global/governance` applied | Policy is the guardrail every session is applied against | Terragrunt, by the engineer |
| `_global/monitoring` applied | Security alerts must survive teardown; the daily-cap Log Analytics workspace must survive teardown | Terragrunt, by the engineer |

## Order on a fresh tenant

```mermaid
flowchart TB
    B1[Azure sign-up<br/>Owner account, break-glass x2]
    B2[az login<br/>ARM_SUBSCRIPTION_ID exported]
    B3[Claude Code config<br/>CLAUDE.md, .claude/, .mcp.json]
    B4[terraform/bootstrap<br/>plain Terraform, local state<br/>→ rg-shared-tfstate, sttfstateplatform]
    B5[Migrate bootstrap state<br/>into the new account]
    B6[_global/foundation<br/>Terragrunt, azurerm backend]
    B7[_global/monitoring<br/>Log Analytics daily cap]
    B8[_global/governance<br/>management groups, Azure Policy, exemption<br/>Entra groups, PIM eligibilities, break-glass]
    B9[Wait ~30 min for policy to take effect<br/>see 'Policy propagation', below]
    B10[Phase 1 complete<br/>normal sessions can start]

    B1 --> B2 --> B3 --> B4 --> B5 --> B6 --> B7 --> B8 --> B9 --> B10

    classDef manual fill:#fef3c7,stroke:#b45309
    classDef tg fill:#efedff,stroke:#7c3aed
    classDef wait fill:#e6f1fb,stroke:#185fa5
    class B1,B2,B3 manual
    class B4,B5,B6,B7,B8 tg
    class B9 wait
```

Steps `B1`–`B3` are manual and happen once in a human's lifetime per tenant.
Steps `B4`–`B8` are the first Terraform applied in this project. They are the subject of phase 1 (`v0.1`) and phase 2 (`v0.2`); see [Portfolio Delivery Plan](19-portfolio-delivery-plan.md).

### B4 — `terraform/bootstrap/`

- Plain Terraform (no Terragrunt), with **local state** on the engineer's machine. There is no backend yet to store it in.
- Creates: the `rg-shared-tfstate` resource group and the `sttfstateplatform` storage account with three containers: `tfstate-hub`, `tfstate-dev`, and `tfstate-prod`. The account has shared-key access disabled, blob versioning on, blob soft delete for 30 days, a delete lock, and Entra ID as the only authentication path.
- Each container's ACL is scoped to the pipeline identity for that environment (`id-oidc-hub`, `id-oidc-dev`, `id-oidc-prod`). The engineer is granted Storage Blob Data Contributor on each container for the initial applies.
- `env.hcl` in each environment declares `state_account = "sttfstateplatform"` and `state_container = "tfstate-<env>"`, read from the matching `ARM_STATE_ACCOUNT_<ENV>` and `ARM_STATE_CONTAINER_<ENV>` environment variables. `root.hcl` reads those locals and passes them to the `remote_state` block.

### B5 — Migrate the bootstrap state

Once the storage account exists, the bootstrap's own state is migrated into it so subsequent bootstrap edits (which are rare) do not depend on one laptop's file:

```bash
cd terraform/bootstrap
cat >backend.tf <<'HCL'
terraform {
  backend "azurerm" {
    resource_group_name  = "rg-shared-tfstate"
    storage_account_name = "sttfstateplatform"
    container_name       = "tfstate-hub"
    key                  = "bootstrap/terraform.tfstate"
    use_azuread_auth     = true
  }
}
HCL
terraform init -migrate-state
```

The local `terraform.tfstate` and `terraform.tfstate.backup` files are then deleted; they are already covered by `.gitignore`.

### B6 — `_global/foundation`

Applied by the engineer locally with Terragrunt (CI holds no subscription-wide rights). Creates every `rg-<env>-<purpose>` resource group used by later stacks (hub, dev, prod, `rg-ci-test`), the OIDC user-assigned identities and their federated credentials, role assignments scoped to those resource groups, budgets, the public DNS zone, `sp-claude-reader`, and the cost-export storage account.

### B7 — `_global/monitoring`

One Log Analytics workspace with a daily cap, Activity Log and Entra diagnostic settings, the action group and the first security alert rules. Applied before governance so the governance stack can attach diagnostic settings to its own resources.

### B8 — `_global/governance`

Management groups, policy definitions, initiatives, assignments and exemptions; Entra groups; PIM eligibilities (during the Entra ID P2 trial, started here per [Security](11-security.md)); break-glass accounts.

**State-account policy exemption.** The "deny public network access on Storage" rule is defined and assigned in this step. The state storage account created in B4 breaks that rule on purpose (shared keys disabled, Entra-only, but reachable from GitHub-hosted runners and the engineer's machine over the public endpoint). The exemption for `sttfstateplatform` is created **in the same apply** as the rule, so the account is exempt from the first moment the rule exists. Since the account was created *before* the rule (B4 ran before B8), no retroactive compliance error occurs. On a re-run that recreates the state account (rare, blocked by `prevent_destroy`), the exemption must exist before the account is recreated; the ADR for the exemption documents this path.

### B9 — Policy propagation wait

**Azure Policy takes 5–30 minutes to take effect after an assignment is created.** During that window the policy appears in the portal but neither audits nor denies yet. A Base Edition session that applies during this window would see "no deny" and misread it as "compliant".

The design handles this in two ways:

1. **`_global/governance` is applied once in phase 2 and then survives every teardown.** The propagation wait is paid once in the whole project, not every session.
2. **Phase 2 ends with a verification step**, before phase 3 starts: a short script (`scripts/smoke/wait-for-policy.sh`) creates a deliberately non-compliant test resource in `rg-ci-test` (a storage account with public network access enabled, and one of the named expensive SKUs from the budget guard deny list) and polls for the Policy deny or an Activity Log `PolicyEvaluationDetails` event. The script exits 0 once the deny fires or a 30-minute timeout is reached. Phase 2 is not released until it passes.

Normal sessions after phase 2 do not pay this wait at all, because policy is already live.

**For later edits to `_global/governance`** (adding a new policy, tightening a scope): the engineer applies it, then re-runs `wait-for-policy.sh` against the new rule, then runs no other apply against affected scopes until it passes.

## Order on a fresh re-bootstrap (recovery scenario)

If the state account is lost (platform-wide disaster; not covered by Base Edition's `prevent_destroy` + versioning), the recovery order differs because the policy already exists:

1. Fail over the state storage account to the secondary region if available (see [`13-storage-backup-dr.md`](13-storage-backup-dr.md)).
2. If a full recreate is needed, **first** create the policy exemption for the new account's name in `_global/governance` (manual portal action is acceptable; the state is lost, so Terragrunt cannot help here).
3. Only then recreate the state account via `terraform/bootstrap/`.
4. Import the recreated state account into the bootstrap state, re-migrate the bootstrap state, and re-apply `_global/*`.

This path is documented for completeness; the Base Edition's `prevent_destroy` and versioning should keep it from ever running.

## What the README index says

This file sits alongside the numbered architecture files but is not a topic like the others — it describes a one-time procedure. The [README index](README.md) lists it under *Foundation — read these before anything else* with the note "on a fresh tenant only".

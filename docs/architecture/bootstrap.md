# Bootstrap: first-time manual order

*Owner: Mahmood Rajput · Status: planned · ADRs: [0003](../adr/0003-persistent-key-vault.md)*

Most of the platform is created from code and destroyed every evening. A handful of objects cannot be, because the tools that build the rest need them first. This file is the one place that records that order.

Read this once before starting phase 1a on a fresh tenant. Later sessions never run it; the persistent layer and the state account survive every teardown.

Related: [IaC with Terragrunt](05-iac-terragrunt.md) for the persistent layer, [Governance](04-governance-enterprise-layer.md) for the state-account policy exemption, [Security](11-security.md) for the license plan.

## What has to exist before Terragrunt can run

| Thing | Why it is first | Created by |
| --- | --- | --- |
| Azure tenant with an Owner account | Every API call signs in as somebody | Manual (Azure Pay-As-You-Go sign-up; see [Security](11-security.md)) |
| Two break-glass accounts with permanent Global Administrator | Nothing else may lock the tenant out — the break-glass accounts have no PIM and no Conditional Access policy. Microsoft's [mandatory MFA](https://learn.microsoft.com/en-us/entra/identity/authentication/concept-mandatory-multifactor-authentication) applies to them too, so register a passkey (FIDO2) on each one when you create it | Manual, Entra admin center |
| Azure CLI logged in as the Owner, with the target subscription set | Terraform's `azurerm` provider reads this login | `az login`, `az account set` |
| `ARM_SUBSCRIPTION_ID_GLOBAL`, `ARM_SUBSCRIPTION_ID_HUB`, `ARM_SUBSCRIPTION_ID_DEV`, `ARM_SUBSCRIPTION_ID_PROD` and `ARM_STATE_ACCOUNT_GLOBAL`, `ARM_STATE_ACCOUNT_HUB`, `ARM_STATE_ACCOUNT_DEV`, `ARM_STATE_ACCOUNT_PROD` set in the shell (and never committed) | `env.hcl` reads the matching variable, with no default, so a missing one fails at once; the repo is public. In this project all four subscription IDs point to the same subscription, and all four state account variables hold the same account name | Manual, `export ARM_SUBSCRIPTION_ID_HUB=…` etc., or direnv `.envrc` outside the repo |
| `AZURE_DEVOPS_ORG` and `AZURE_DEVOPS_PAT_B64` set in the shell | Claude Code's MCP server reads them; the repo is public | Manual, direnv `.envrc` outside the repo (see [Claude Code Setup](18-claude-code-setup.md)) |
| The Terraform state storage account | Every Terragrunt stack writes its state here | **`terraform/bootstrap/`** (plain Terraform, local state, applied once by the engineer) |
| `_global/foundation` applied | Every later stack reads resource groups, OIDC identities and budgets from it | Terragrunt, by the engineer |
| `_global/governance` applied | Policy is the guardrail every session is applied against | Terragrunt, by the engineer |
| `_global/monitoring` applied | Security alerts must survive teardown; the daily-cap Log Analytics workspace must survive teardown | Terragrunt, by the engineer |

## Order on a fresh tenant

```mermaid
flowchart TB
    B1[Azure Pay-As-You-Go sign-up<br/>Owner account, break-glass x2 with passkeys]
    B2[az login<br/>ARM_SUBSCRIPTION_ID exported]
    B3[Claude Code config<br/>CLAUDE.md, .claude/, .mcp.json]
    B4[terraform/bootstrap<br/>plain Terraform, local state<br/>→ rg-shared-tfstate, sttfstatep6k1gb]
    B5[Migrate bootstrap state<br/>into the new account]
    B6[_global/foundation<br/>Terragrunt, azurerm backend]
    B7[_global/monitoring<br/>Log Analytics daily cap]
    B8[_global/governance<br/>management groups, Azure Policy, exemption<br/>Entra groups, PIM eligibilities, break-glass]
    B9[Wait ~30 min for policy to take effect<br/>see 'Policy propagation', below]
    B10[Phases 1a to 2 complete<br/>normal sessions can start]

    B1 --> B2 --> B3 --> B4 --> B5 --> B6 --> B7 --> B8 --> B9 --> B10

    classDef manual fill:#fef3c7,stroke:#b45309
    classDef tg fill:#efedff,stroke:#7c3aed
    classDef wait fill:#e6f1fb,stroke:#185fa5
    class B1,B2,B3 manual
    class B4,B5,B6,B7,B8 tg
    class B9 wait
```

Steps `B1`–`B3` are manual and happen once per tenant. Steps `B4`–`B5` cover phase 1a (`v0.1.0-a`), `B6`–`B7` cover phase 1b (`v0.1.0-b`) and `B8` covers phase 2 (`v0.2`); see [Delivery Plan](19-delivery-plan.md).

### B4 — `terraform/bootstrap/`

- Plain Terraform (no Terragrunt), with **local state** on the engineer's machine. There is no backend yet to store it in.
- Creates: the `rg-shared-tfstate` resource group and the `sttfstatep6k1gb` storage account with four containers: `tfstate-hub`, `tfstate-dev`, `tfstate-prod` and `tfstate-global` (state of the `_global` stacks and of bootstrap itself, writable by the engineer only; see [ADR 0019](../adr/0019-global-state-and-plan-access.md)). The account has shared-key access disabled, blob versioning on, blob soft delete for 30 days, a delete lock, and Entra ID as the only authentication path.
- Each container's ACL is scoped to the CI identities for that environment: `mi-ci-<env>` (apply and destroy) can write, and `mi-ci-<env>-plan` can only read ([ADR 0020](../adr/0020-github-settings-as-code.md)). The engineer is granted Storage Blob Data Contributor on each container for the initial applies.
- `env.hcl` in each environment declares `state_account`, read from the `ARM_STATE_ACCOUNT_<ENV>` environment variable, and `state_container`, a fixed value in `env.hcl` (for example `tfstate-hub`); `root.hcl` wires these into the `remote_state` block (see [Infrastructure as Code](05-iac-terragrunt.md)).
- Also registers the `Microsoft.Compute/EncryptionAtHost` subscription feature via a `null_resource` local-exec. This is a one-time, permanent operation required before any AKS node pool with `enable_host_encryption = true` can be created in phase 3 (see [ADR 0015](../adr/0015-aks-encryption-at-host.md)). **Registration takes 15–30 minutes.** The apply will complete immediately but the feature is not usable until registration reaches `Registered` state. Check progress with:

  ```bash
  az feature show --namespace Microsoft.Compute --name EncryptionAtHost --query properties.state -o tsv
  ```

  Do not start phase 3 until the output is `Registered`.

### B5 — Migrate the bootstrap state

Once the storage account exists, the bootstrap's own state is migrated into it so subsequent bootstrap edits (which are rare) do not depend on one laptop's file:

```bash
cd terraform/bootstrap
cat >backend.tf <<'HCL'
terraform {
  backend "azurerm" {
    resource_group_name  = "rg-shared-tfstate"
    storage_account_name = "sttfstatep6k1gb"
    container_name       = "tfstate-global"
    key                  = "bootstrap/terraform.tfstate"
    use_azuread_auth     = true
  }
}
HCL
terraform init -migrate-state
```

The local `terraform.tfstate` and `terraform.tfstate.backup` files are then deleted; they are already covered by `.gitignore`.

The bootstrap state lives in `tfstate-global`, not in a CI-writable container, because it describes the state account and its role assignments ([ADR 0019](../adr/0019-global-state-and-plan-access.md)). A tenant that already migrated into `tfstate-hub` changes `container_name` and runs `terraform init -migrate-state` once.

### B6 — `_global/foundation`

Applied by the engineer locally with Terragrunt (CI holds no subscription-wide rights). Creates every `rg-<env>-<purpose>` resource group used by later stacks (hub, dev, prod, `rg-ci-test`), the OIDC user-assigned identities and their federated credentials, role assignments scoped to those resource groups, budgets, `sp-claude-reader`, and the cost-export storage account.

### B7 — `_global/monitoring`

One Log Analytics workspace with a daily cap, Activity Log and Entra diagnostic settings, the action group and the first security alert rules. Applied before governance so the governance stack can attach diagnostic settings to its own resources.

### B8 — `_global/governance`

Management groups, policy definitions, initiatives, assignments and exemptions; Entra groups; PIM eligibilities (during the Entra ID P2 trial, started here per [Security](11-security.md)); break-glass accounts.

**State-account policy exemption.** The "deny public network access on Storage" rule is defined and assigned in this step. The state storage account created in B4 breaks that rule on purpose (shared keys disabled, Entra-only, but reachable from GitHub-hosted runners and the engineer's machine over the public endpoint). The exemption for `sttfstatep6k1gb` is created **in the same apply** as the rule, so the account is exempt from the first moment the rule exists. Since the account was created *before* the rule (B4 ran before B8), no retroactive compliance error occurs. On a re-run that recreates the state account (rare, blocked by `prevent_destroy`), the exemption must exist before the account is recreated; the ADR for the exemption documents this path.

### B9 — Policy propagation wait

**Azure Policy takes 5–30 minutes to take effect after an assignment is created.** During that window the policy appears in the portal but neither audits nor denies yet. A Base Edition session that applies during this window would see "no deny" and misread it as "compliant".

The design handles this in two ways:

1. **`_global/governance` is applied once in phase 2 and then survives every teardown.** The propagation wait is paid once in the whole project, not every session.
2. **Phase 2 ends with `scripts/smoke/wait-for-policy.sh`**: creates a deliberately non-compliant resource in `rg-ci-test` and polls for the Policy deny or an Activity Log `PolicyEvaluationDetails` event (30-minute timeout). Phase 2 is not released until it passes.

Normal sessions after phase 2 do not pay this wait. For any later `_global/governance` edit: apply, then re-run `wait-for-policy.sh`, then apply dependent stacks.

## Order on a fresh re-bootstrap (recovery scenario)

If the state account is lost (platform-wide disaster; not covered by Base Edition's `prevent_destroy` + versioning), the recovery order differs because the policy already exists:

1. Fail over the state storage account to the secondary region if available (see [`13-storage-backup-dr.md`](13-storage-backup-dr.md)).
2. If a full recreate is needed, **first** create the policy exemption for the new account's name in `_global/governance` (manual portal action is acceptable; the state is lost, so Terragrunt cannot help here).
3. Only then recreate the state account via `terraform/bootstrap/`.
4. Import the recreated state account into the bootstrap state, re-migrate the bootstrap state, and re-apply `_global/*`.

This path is documented for completeness; the Base Edition's `prevent_destroy` and versioning should keep it from ever running.

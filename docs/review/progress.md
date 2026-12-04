# Review progress

The work in [`architecture-review-2026-12.md`](architecture-review-2026-12.md) is too long for one session, so this file keeps the state in the repository. **Read this file first when starting a session or continuing the review.** Do not redo finished layers.

## Current state

- **Branch:** `docs/review-l1-l4`
- **Current step:** L4 complete. Next: open PR 1 (`docs/review-l1-l4`), then start a fresh branch `docs/review-l5-l8` from `main` after PR 1 merges.
- **Layers done:** Step 0 (commit `fa05230`); L1 (commit `df817a4`); L2 (commit `1179996`); L3 (commit `c9d9629`); L4 (commit `3a04397`).
- **PR status:** PR 1 (`docs/review-l1-l4`) covers Step 0 plus L1–L4; ready to open after this commit.

## ADRs drafted

- **ADR 0001 — Enterprise modules in the repository.** Accepted 2026-12-03. Doc 06 guards table, doc 07 Enterprise module tests, doc 19 Enterprise-authored-alongside-Demo line all landed in L4.
- **ADR 0002 — Prod approval gate for an engineer.** **Accepted** 2026-12-03: no approval gate on the prod environment; the PR review on `main` is the one real checkpoint. Rationale: in the portfolio / small-consultancy / small-company contexts this platform targets, one engineer owns the infrastructure end to end; a second GitHub account they also own is a speed bump without a second brain. Required reviewers come back on at the first team member — a repository-settings change plus a CODEOWNERS edit, no Terraform change. Docs 04, 06, 11 updated.
- **ADR 0003 — Key Vault in the persistent layer.** Proposed 2026-12-04 (superseding a 2026-12-03 draft of a session-scoped vault with `az keyvault purge` at teardown). Key Vault moves into `_global/foundation`, purge protection on everywhere; `scripts/bootstrap/secrets.yaml` is the single inventory, `seed-vault.sh` generates platform-generated secrets create-if-missing and skips `external: true` entries (Grafana OIDC client secret, ArgoCD GitHub auth — engineer sets by hand once, dependent pods fail loudly if absent). Terraform reads via `data "azurerm_key_vault_secret"`, never writes. Docs 06, 11, 13, 14 and 20 still describe the superseded state; they will be rewritten on acceptance.

## Carried forward to later layers

- **`scripts/smoke/wait-for-policy.sh`:** write in phase 2 (not this session); referenced by doc 04 and `bootstrap.md`.
- **`policy/keyvault.rego`:** write in phase 2 along with the other Conftest rules; asserts purge protection on for every Key Vault, per ADR 0003.
- **`policy/profile.rego` and the Azure Policy Deny on `profile = enterprise`:** write in phase 2 (both are called out in the delivery plan now).
- **`scripts/bootstrap/secrets.yaml`:** write in phase 1b (v0.1b), per ADR 0003; one inventory of every secret, one line per entry, `external: true` marker on secrets the engineer sets by hand.
- **`scripts/bootstrap/seed-vault.sh`:** write in **phase 3** (not phase 1b — until then the vaults have no PE and the engineer's laptop has no path to the data plane), per ADR 0003. The script runs from the hub runner, iterates the YAML, creates-if-missing with a random value for platform-generated entries and skips `external: true` entries. Idempotent on later runs. Also supports `--rotate <name>` for scheduled or emergency rotation.

## Plan

Three PRs, each small enough to review properly:

- **PR 1 — `docs/review-l1-l4`:** Step 0 plus L1–L4. Opened after L4; waits for the engineer's review before PR 2 starts.
- **PR 2 — `docs/review-l5-l8`:** L5–L8, branched from `main` after PR 1 merges.
- **PR 3 — `docs/review-l9-l12`:** L9–L12, including the scope ADR.

## Working rules

- Finish one layer before starting the next. Each layer is one commit (`docs(L2): …`).
- Update this file at the end of every layer and before every pause. Commit it with the layer.
- If context is getting full, finish the current layer, update this file, commit, and tell the engineer to start a fresh session. Never leave a layer half done.

## Open questions for the engineer

None from L1–L4 beyond the ADR decisions below.

## ADRs waiting for a decision

1. **[ADR 0003 — Key Vault in the persistent layer](../adr/0003-persistent-key-vault.md)** (Proposed 2026-12-04, from L4). Key Vault moves into `_global/foundation` (persistent), one vault per environment, 90-day soft delete and purge protection on in both Demo and Enterprise. Network split: the KV resources and the `privatelink.vaultcore.azure.net` DNS zone are persistent, each environment's PE and VNet link are session-scoped. One inventory file (`scripts/bootstrap/secrets.yaml`), one script (`seed-vault.sh` — runs from the hub runner in phase 3 after the first PE exists): the script generates random values create-if-missing for platform-generated entries and skips `external: true` entries (Grafana OIDC, ArgoCD GitHub auth — engineer sets by hand once per vault lifetime). Rotation is by new version (Azure KV supports multiple versions per secret); the platform never deletes secrets. Terraform reads via `data "azurerm_key_vault_secret"`, never writes. Supersedes a 2026-12-03 draft of a session-scoped vault with `az keyvault purge` at teardown; docs 06, 11, 13, 14 and 20 still describe the superseded state and will be rewritten on acceptance.

ADRs 0001 and 0002 are Accepted. The scope ADR drafted in L12 is the most important and must be decided before the delivery plan changes.

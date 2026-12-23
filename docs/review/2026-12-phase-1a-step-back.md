# Phase 1a step-back review

*Reviewer: Mahmood Rajput, with Claude · Date: 2026-12-22 · Work item: AB#41 (story AB#38) · Release: `v0.1.0-a` · Requirements: CR-02, CR-03, CR-05, OR-03*

This review checks the threat model ([`22-threat-model.md`](../architecture/22-threat-model.md)) against what Phase 1a actually built, then steps back to ask what the phase left open. It only reads the repository: it does not check live GitHub or Azure settings, because the review identity cannot read them. Items marked **verify** need the engineer to confirm the live setting.

## What Phase 1a built

- State account `sttfstatep6k1gb` in `swedencentral` (`terraform/bootstrap/`), applied by the engineer (AB#31, ADR 0016).
- Four workflows: `docs`, `terraform`, `renovate`, and `release-please` (new in this PR). Every third-party Action is pinned to a full commit SHA.
- Branch protection script (`scripts/setup-branch-protection.sh`), `CODEOWNERS`, Renovate, and the Claude Code hooks and permissions in `.claude/`.

## Threats checked against the code

| Threat | Claim in the threat model | What the code shows | Result |
| --- | --- | --- | --- |
| TM-51 | Third-party Actions pinned to a full SHA | All `uses:` lines in four workflows carry a 40-character SHA | Holds |
| TM-31 | Entra-only auth, delete lock, named identities | `shared_access_key_enabled = false`, `CanNotDelete` lock, role assignments per container | Holds. The public endpoint is an accepted risk (checkov skips cite `bootstrap.md` § B8) |
| TM-32 | Blob versioning and 30-day soft delete allow rollback | Versioning on, blob soft delete 30 days | Holds for blobs; see finding F2 for containers |
| TM-16, TM-46 | "PR review on `main` required"; CODEOWNERS "require a human review before merge" | The protection script requires status checks (`check`, `lint`) with `enforce_admins`, and sets `required_pull_request_reviews: null` | Overstated; see finding F1 |
| TM-45 | `block-prod.sh` and a read-only identity bound Claude's Azure actions | Hook present in `.claude/hooks/`; Azure mutations are denied in permissions | Holds |

## Findings

| ID | Finding | Severity | Disposition |
| --- | --- | --- | --- |
| F1 | **Review requirement is overstated.** TM-16 and TM-46 say a PR review is required and CODEOWNERS enforce it. In Base Edition one engineer owns the repo (CON-04), so the real control is required status checks plus an engineer-only merge, with Claude never merging. [`11-security.md`](../architecture/11-security.md#pr-review-policy) already says "green checks and a self-review". | Medium (wording, no control lost) | Fixed in this PR: TM-16 and TM-46 now state the actual control. A second reviewer becomes a requirement at two engineers |
| F2 | **State containers have no soft delete.** [`13-storage-backup-dr.md`](../architecture/13-storage-backup-dr.md) lists "container soft delete" for the state account. `terraform/bootstrap/main.tf` sets only blob soft delete. The `CanNotDelete` lock covers the account, not a data-plane container delete, so deleting `tfstate-dev` would not be recoverable. | Medium | Open. Needs a `container_delete_retention_policy` change in bootstrap and an engineer-run apply. Tracked as AB#57 under Phase 1b |
| F3 | **The release workflow is a new write path.** `release-please.yml` holds `contents: write` and `pull-requests: write` on pushes to `main`. It is SHA-pinned and cannot reach Azure, but it is not in the threat register. | Low | Fixed in this PR: noted under TM-16 |
| F4 | **The release PR will not get its required checks.** PRs opened with the default `GITHUB_TOKEN` do not trigger other workflows, so `check` and `lint` never run on the release PR, and with `enforce_admins` it cannot merge. | High for the release (blocks AB#42) | Decided 2026-12-22: `release-please.yml` uses the same PAT secret as `renovate.yml` (`RENOVATE_TOKEN`), so its PR triggers CI. Checked 2026-12-23: the PAT has Read and write on code, issues, pull requests and workflows, so contents and pull requests write are covered. It is broader than release-please needs; since 2026-12-23 `release-please.yml` uses its own narrower `RELEASE_PLEASE_TOKEN` (contents and pull requests only; AB#51) |
| F5 | **Live GitHub settings are unverified.** The review reads the protection script, not the live branch rule. | Low | **Verify:** the engineer confirms branch protection on `main` and that "Allow GitHub Actions to create and approve pull requests" is on (stated on 2026-12-22) |
| F6 | **`conftest verify` passes by skipping.** `policy/` does not exist yet, so the step exits 0 with "No .rego policy files found". This is correct until Phase 2, but the Phase 1a "done when" lists it as a gate. | Low | Accepted until the first policy rule lands; the first Phase 2 policy PR must add its Conftest rule (governance rule) |

**F4 decision:** the engineer chose to reuse the Renovate PAT for the first release. The alternatives were a dedicated release token and closing and reopening the release PR by hand (fragile). The shared token also carries issues and workflows write, which release-please does not need, and a leak exposes both workflows. That is accepted for the first release only; AB#51 splits it. The action uses the PAT's scope, not the `permissions:` block of the workflow. Tags are not covered by branch protection, so AB#51 also decides tag protection for `v*`.

## Step-back: open items that had no ticket

| Item | Why it matters | Proposed handling |
| --- | --- | --- |
| Free trial ends about 2027-01-08 | An upgrade to pay-as-you-go removes the spending limit, so the €500 cap (CON-03) would rest on budget alerts only | Draft a budget-control ADR (Proposed) before the upgrade; Phase 1b budgets stack implements it |
| swedencentral vCPU quota and price | ADR 0016 left both unchecked; the first AKS apply needs them | Check before the Phase 3 AKS apply and record in [`14-cost-estimate.md`](../architecture/14-cost-estimate.md) |
| `resource_manager_id` is deprecated in `terraform/bootstrap/main.tf` | Provider upgrade will warn and later fail | Replace with `id` in a small Phase 1b change |
| `conftest` is not installed in the dev container | The hook and local runs cannot run `conftest verify` | Add to the dev container; CI already installs it |

## Verdict

No finding blocks tagging `v0.1.0-a` except **F4**, which blocks merging the release PR until the PAT scope is verified (F5). F1, F3 and the F4 workflow change are in this PR. F2, F5 and the four open items are recorded here for the engineer to ticket.

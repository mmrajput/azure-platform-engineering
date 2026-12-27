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
| TM-32 | Blob versioning and 30-day soft delete allow rollback | Versioning on, blob soft delete 30 days | Holds for blobs and, since 2026-12-27, for containers (finding F2 resolved) |
| TM-16, TM-46 | "PR review on `main` required"; CODEOWNERS "require a human review before merge" | The protection script requires status checks (`check`, `lint`) with `enforce_admins`, and sets `required_pull_request_reviews: null` | Overstated; see finding F1 |
| TM-45 | `block-prod.sh` and a read-only identity bound Claude's Azure actions | Hook present in `.claude/hooks/`; Azure mutations are denied in permissions | Holds |

## Findings

| ID | Finding | Severity | Status and ticket |
| --- | --- | --- | --- |
| F1 | **Review requirement is overstated.** TM-16 and TM-46 say a PR review is required and CODEOWNERS enforce it. In Base Edition one engineer owns the repo (CON-04), so the real control is required status checks plus an engineer-only merge, with Claude never merging. [`11-security.md`](../architecture/11-security.md#pr-review-policy) already says "green checks and a self-review". | Medium (wording, no control lost) | **Fixed** in this PR. TM-16 and TM-46 state the actual control. A second reviewer becomes a requirement at two engineers |
| F2 | **State containers had no soft delete.** [`13-storage-backup-dr.md`](../architecture/13-storage-backup-dr.md) lists "container soft delete" for the state account. `terraform/bootstrap/main.tf` set only blob soft delete. The `CanNotDelete` lock covers the account, not a data-plane container delete, so deleting `tfstate-dev` would not have been recoverable. | Medium | **Resolved** on 2026-12-27 (AB#57, PR #62). `container_delete_retention_policy` is set to 30 days in `terraform/bootstrap`; the engineer applied it and `az storage account blob-service-properties show` returned `containerDeleteRetentionPolicy` enabled with 30 days |
| F3 | **The release workflow is a new write path.** `release-please.yml` holds `contents: write` and `pull-requests: write` on pushes to `main`. It is SHA-pinned and cannot reach Azure, but it was not in the threat register. | Low | **Fixed** in this PR. Noted under TM-16, including that the PAT's scope is the effective limit |
| F4 | **The release PR would not get its required checks.** PRs opened with the default `GITHUB_TOKEN` do not trigger other workflows, so `check` and `lint` never run on the release PR, and with `enforce_admins` it cannot merge. | High for the release | **Fixed** in this PR: `release-please.yml` uses its own PAT, `RELEASE_PLEASE_TOKEN` (contents and pull requests only; runbook CI-04). Proven by the first release-please run; tag protection for `v*` still to decide (AB#51) |
| F5 | **Live GitHub settings are unverified.** The review reads the protection script, not the live branch rule. | Low | **Verified.** The engineer confirmed on 2026-12-23 that branch protection on `main` is complete and matches the script. "Allow GitHub Actions to create and approve pull requests" is on (stated 2026-12-22). Not re-read by Claude, which cannot read live GitHub settings |
| F6 | **`conftest verify` passes by skipping.** `policy/` does not exist yet, so the step exits 0 with "No .rego policy files found". This is correct until Phase 2, but the Phase 1a "done when" lists it as a gate. | Low | **Accepted** until the first policy rule lands. The first Phase 2 policy PR must add its Conftest rule (governance rule) |

**How F4 was decided.** The engineer first reused the Renovate PAT (`RENOVATE_TOKEN`) so the release PR could start CI. Its scope turned out to be wider than release-please needs (issues and workflows write), so the engineer gave release-please its own token. The alternative, closing and reopening the release PR by hand, was rejected as fragile. Two limits remain: the action uses the PAT's scope, not the `permissions:` block of the workflow, and branch protection does not cover tags.

## Step-back: open items that had no ticket

| Item | Why it matters | Ticket |
| --- | --- | --- |
| Free trial ends about 2027-01-08 | An upgrade to pay-as-you-go removes the spending limit, so the €500 cap (CON-03) would rest on budget alerts only. Needs a Proposed budget-control ADR before the upgrade | AB#59 |
| swedencentral vCPU quota and price | ADR 0016 left both unchecked; the first AKS apply needs them. Record in [`14-cost-estimate.md`](../architecture/14-cost-estimate.md) | AB#60 |
| `resource_manager_id` is deprecated in `terraform/bootstrap/main.tf` | A provider upgrade will warn and later fail | AB#61 |
| `conftest` is not installed in the dev container | The hook and local runs cannot run `conftest verify`; CI already installs it | AB#62 |

## Verdict

Nothing blocks tagging `v0.1.0-a`. The engineer has confirmed the live branch protection (F5). The first release-please run shows whether the new token works. If it fails with a 403 on labels, add Issues read and write to `RELEASE_PLEASE_TOKEN` (runbook CI-04). F2 and the four open items are ticketed under Phase 1b.

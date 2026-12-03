# ADR 0002 — Prod approval gate for an engineer

- **Status:** Accepted — **Option C** (no approval gate)
- **Decided by:** engineer, 2026-12-03
- **Applies to:** L3 (identity and access), L4 (prod apply/destroy workflows), [`11-security.md`](../architecture/11-security.md) (GitHub OIDC table), [`04-governance-enterprise-layer.md`](../architecture/04-governance-enterprise-layer.md) (GitHub Actions row)

## Decision

**No approval gate on the prod environment.** The prod `apply` and `destroy` workflows run through a GitHub environment but the environment has no required reviewers and no wait timer. The PR review on `main` is the one real checkpoint; `block-prod.sh` and the OIDC environment scoping protect against *accidental* runs.

In the contexts this platform is designed for — a portfolio project, a small consultancy engagement, or a small-company platform team — the engineer who writes the Terraform is the engineer who is on-call for it. Ninety-nine percent of the time the responsibility for the infrastructure sits with one person end to end; a second GitHub account that same engineer owns is a speed bump without a second brain behind it, and a 15-minute wait timer adds delay without catching anything the PR review did not already catch.

**Note for Enterprise, or even a small team.** As soon as there is a second engineer on the platform, required reviewers come back on — the PR-review-only story stops being enough the moment "I wrote it, I approved it" can be split across two people. In an Enterprise rollout the approver is a GitHub team with `require review from code owners` on `terraform/live/prod/**`, and the required-reviewer setting is flipped back on at the prod environment. This is a settings change on the repository plus one `.github/CODEOWNERS` edit; no Terraform change.

The clearest interview answer: *"Prod has no approval gate in the Demo because one engineer owns it end to end; a second account the same engineer owns would be theatre. The moment a team exists, required reviewers come back on as a repository-settings change — the workflow itself is unchanged."*

## Consequences

- [`11-security.md`](../architecture/11-security.md) GitHub OIDC table: the `mi-ci-prod` row says the environment has no required reviewers and no wait timer in this project; a row in "Enterprise controls not built (accepted risks)" records it.
- [`04-governance-enterprise-layer.md`](../architecture/04-governance-enterprise-layer.md) GitHub Actions row: contrasts **Enterprise:** required reviewers; **Demo:** none.
- [`06-deployment-control.md`](../architecture/06-deployment-control.md) prod apply row: same contrast.
- Project README: one sentence under *Status* stating prod apply has no approval gate in the Demo and that required reviewers come back on at the first team member.
- No `.github/CODEOWNERS` change (no second account to list). No Terraform change.

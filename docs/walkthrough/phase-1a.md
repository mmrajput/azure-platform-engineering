# Phase 1a walkthrough: repository and state (`v0.1.0-a`)

*Owner: Mahmood Rajput · Release: `v0.1.0-a` · Work items: AB#35 (feature), AB#38 (story) · Requirements: OR-03, CR-02, CR-03, CON-03, CON-04*

Phase 1a turns an empty repository into one where every change is checked before it merges, and where Terraform has a safe place to keep its state. Nothing in this phase runs a workload. The scope comes from the [delivery plan](../architecture/19-delivery-plan.md).

## What was built

- **Working agreement for Claude Code.** `CLAUDE.md`, path-scoped rules, slash commands, three review agents and a hook that blocks production commands, with a 40-case test for the hook. See [Claude Code setup](../architecture/18-claude-code-setup.md).
- **CI that gates every pull request.** The `docs` workflow checks links, tone, traceability and diagrams. The `terraform` workflow runs format, validate, TFLint, Checkov, `terraform test` and Conftest. Branch protection makes the two checks required, including for admins. See [Testing](../architecture/07-testing.md).
- **Supply-chain updates.** Renovate watches `gitops/images.lock` and chart versions, and every third-party Action is pinned to a commit SHA.
- **Terraform state backend.** `terraform/bootstrap/` defines the state storage account with Entra-only authentication, versioning, 30-day soft delete and a delete lock. The engineer applied it once by hand. See [Bootstrap](../architecture/bootstrap.md) and [IaC with Terragrunt](../architecture/05-iac-terragrunt.md).
- **Delivery record.** An Azure DevOps board, a runbook of issues met on the way ([`docs/runbook/`](../runbook/README.md)), a per-session cost log, and release-please for changelogs and tags.
- **Reviews.** The threat model was checked against the build ([step-back review](../review/2026-12-phase-1a-step-back.md)).

## Key decisions

- **Sweden Central for the sandbox ([ADR 0016](../adr/0016-sandbox-region-sweden-central.md)).** The first apply failed in West Europe because free trial subscriptions are blocked there. The choice was Sweden Central, which was tested and offers every Base Edition service. Rejected: upgrading to pay-as-you-go to keep West Europe (unproven, and it removes the spending limit) and untested EU regions. Customer deployments still follow [ADR 0013](../adr/0013-primary-region.md).
- **Semver prerelease tags ([ADR 0017](../adr/0017-release-tag-scheme.md)).** The plan said `v0.1a`, which release-please cannot create. The release is `v0.1.0-a`, and the next is `v0.1.0-b`. Rejected: plain `v0.1.0` (loses the phase letter) and hand-made tags (tools cannot order them).
- **ADRs reduced to Decision and Consequences.** Older ADRs carried long option tables. They now keep the decision, one line on what was rejected, and the consequences, and detail lives in the architecture docs. Git history holds the old text.

## Cost impact

The state account costs about €0.01 for the session that created it (source: [session cost log](../cost/sessions.md), read 2026-12-22). Everything else in this phase is GitHub-hosted and free at this scale. No resource runs between sessions beyond the state account, which has no hourly meter. The budget view is in the [cost estimate](../architecture/14-cost-estimate.md).

## Three design questions

**Why can one engineer merge their own pull requests?** The platform has one owner (CON-04). The control is required status checks that apply even to admins, plus a self-review, and Claude Code cannot merge. A second required reviewer applies when the team has two engineers. The review found the threat model had overstated this and corrected it.

**Why is the state account on a public endpoint?** GitHub-hosted runners and the engineer's machine must reach it before the hub network exists. The account allows only Entra identities, has no shared keys, and cannot be deleted without lifting a lock. In Base Edition the public endpoint stays, under a policy exemption with an expiry, because the hub is rebuilt every session ([ADR 0011](../adr/0011-hub-rebuilt-per-session.md)) and GitHub-hosted runners need state access. This is a recorded accepted risk in [Security](../architecture/11-security.md). A customer deployment closes it with a private endpoint, public access disabled, and self-hosted runners in the hub network ([Enterprise components](../architecture/enterprise-components.md)).

**Why build the checks before any infrastructure?** Unvalidated Terraform piles up errors that only appear at apply time. With the checks and branch rules in place first, every later module is tested before it merges, and a mistake costs a pull request instead of a session.

## Known gaps

- **State containers have no soft delete.** The architecture lists it, but the bootstrap code only sets blob soft delete. Fix in phase 1b with an engineer-run apply (finding F2 in the step-back review).
- **No policy rules yet.** `conftest verify` passes because `policy/` is empty. The first governance rule in phase 2 adds its test.
- **No budget control after the trial.** The free trial ends about 2027-01-08. A budget-control ADR is due before the upgrade to pay-as-you-go, because Azure then stops enforcing the €500 cap.
- **SA-02 spike deferred.** Whether PostgreSQL can upgrade tiers in place is tested in phase 1 before the PostgreSQL module exists ([SA-02](../review/spikes/SA-02.md)).
- **No Enterprise Edition components.** By design, only Base Edition is built ([ADR 0001](../adr/0001-base-and-enterprise-editions.md)).

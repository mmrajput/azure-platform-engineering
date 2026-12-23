# Project page text for phase 1a

Draft text for the project page linked from the [repository README](../../README.md#about-this-project). The page lives in a separate repository, so paste these blocks there by hand. Facts come from the [phase 1a walkthrough](phase-1a.md).

## Status block

**Status: phase 1a released (`v0.1.0-a`).** The design is complete: requirements, 17 decision records and a threat model. The repository enforces its own rules in CI, and the Terraform state backend is deployed in Azure. Nothing else runs in Azure yet; the next release, `v0.1.0-b`, adds the persistent foundation layer.

| Phase | Release | Status |
| --- | --- | --- |
| 1a. Repository and state | `v0.1.0-a` | Released |
| 1b. Foundation | `v0.1.0-b` | Next |
| 2 to 4. Governance, hub and cluster, workload in dev | `v0.2` to `v0.4` | Planned |
| 5 and 6. Promotion, SRE and operations | `v0.5`, `v0.6` | Design and recorded walkthrough |

## Workflow block

Work is ticket-driven. Every change starts as an Azure DevOps work item, becomes one branch and one pull request that says `Fixes AB#<id>`, and must pass required checks before the engineer merges it. Checks cover documentation links, tone and traceability, Terraform format, validation, linting, security scanning, plan-only module tests and policy tests. An AI assistant proposes and implements changes inside a fixed permission set. It cannot merge, cannot apply infrastructure and has read-only access to Azure. Releases come from release-please: merging its release PR writes the changelog and creates the tag.

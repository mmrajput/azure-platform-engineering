# Review progress

The work in [`architecture-review-2026-12.md`](architecture-review-2026-12.md) is too long for one session, so this file keeps the state in the repository. **Read this file first when starting a session or continuing the review.** Do not redo finished layers.

## Current state

- **Branch:** `docs/review-l9-l12`
- **Current step:** **L12 complete — review done end to end.** Next: open PR 3, engineer decides ADR 0010.
- **Layers done:** Step 0, L1–L4 landed on `main` in PR 1 (merge commit `b356c3b`). L5–L8 landed on `main` in PR 2 (merge commit `af7c306`). L9–L12 are on `docs/review-l9-l12`.
- **PR status:** PR 2 merged 2026-12-05. PR 3 (`docs/review-l9-l12`) covers L9–L12 and is ready to open.

## ADRs drafted

- **ADR 0001 — Enterprise modules in the repository.** Accepted 2026-12-03. Doc 06 guards table, doc 07 Enterprise module tests, doc 19 Enterprise-authored-alongside-Demo line all landed in L4.
- **ADR 0002 — Prod approval gate for an engineer.** **Accepted** 2026-12-03: no approval gate on the prod environment; the PR review on `main` is the one real checkpoint. Rationale: in the portfolio / small-consultancy / small-company contexts this platform targets, one engineer owns the infrastructure end to end; a second GitHub account they also own is a speed bump without a second brain. Required reviewers come back on at the first team member — a repository-settings change plus a CODEOWNERS edit, no Terraform change. Docs 04, 06, 11 updated.
- **ADR 0003 — Key Vault in the persistent layer.** **Accepted** 2026-12-04 (superseding a 2026-12-03 draft of a session-scoped vault with `az keyvault purge` at teardown). Key Vault lives in `_global/foundation`, purge protection on everywhere, PEs session-scoped in hub/02-shared + dev/network + prod/network. `scripts/bootstrap/secrets.yaml` is the single inventory; `seed-vault.sh` (phase 3, from the hub runner) generates platform-generated secrets create-if-missing and skips `external: true` entries. Rotation by new version. Downstream docs 03, 05, 06, 08, 11, 13, 14, 20 updated.
- **ADR 0004 — ArgoCD exec-provider auth to private AKS clusters.** **Accepted** 2026-12-04. `argocd-k8s-auth azure` with Workload Identity federation (`AAD_LOGIN_METHOD=workloadidentity` + the four `AZURE_*` env vars) is the one path for ArgoCD to reach every private spoke API. ArgoCD pinned to v2.12.x. Smoke test `scripts/smoke/argocd-exec.sh` runs at the end of phase 3. Doc 08 cluster-secret-bridge caveat replaced with a pointer at the ADR.
- **ADR 0005 — Secrets delivery: Secrets Store CSI driver, not External Secrets Operator.** **Accepted** 2026-12-04. Records the choice that was implicit in the design. Reasons: first-party AKS add-on, no long-lived K8s `Secret` by default, pod fails loudly on missing secret, per-workload scope, rotation already designed around CSI. Doc 11 K8s Identity-and-secrets row now links the ADR.
- **ADR 0006 — ACR stays session-scoped; ghcr.io is the persistent upstream.** **Accepted** 2026-12-04. ACR Premium stays session-scoped (€0.07/hour while a session runs, €0 between). `ghcr.io/<owner>/<repo>` holds the canonical signed-and-attested images for free (public repo). Per-session `after_hook` on `hub/02-shared` uses `oras cp` + `cosign copy` from ghcr.io, not `az acr import` from Docker Hub — no re-signing, no Docker Hub rate limit. Docs 08, 11, 14 updated.
- **ADR 0007 — Saleor uses a password in Key Vault for PostgreSQL, not Entra ID.** **Accepted** 2026-12-04. Platform default stays Entra ID with Workload Identity; Saleor is the recorded exception because psycopg has no first-class AAD token refresh. `pg-admin-password` sits in Key Vault (ADR 0003), mounted through the Secrets Store CSI driver. Doc 11 phase-4 bullet updated.
- **ADR 0008 — Saleor migrations and seed data: PreSync hook plus a Blob seed restore.** **Accepted** 2026-12-04. PreSync hook with `hook-weight: "-1"` and `hook-delete-policy: BeforeHookCreation`; dev DB bootstraps from `st-seed-<region>/seed/saleor-<version>.sql.gz`. Expected ~30 seconds per session instead of 4–8 minutes. Doc 10 migrations row updated.
- **ADR 0009 — SLO tool is Sloth; Saleor instruments with django-prometheus.** **Accepted** 2026-12-05. SLOs as YAML in `docs/slo/<service>.yaml`; Sloth renders to `PrometheusRule` at CI time. Saleor adds django-prometheus to the chart image; Celery uses prometheus-client multiprocess collector on a sidecar. Docs 12 and 21 updated.
- **ADR 0010 — Delivery scope against the €500 budget.** **Proposed** 2026-12-05, recommended Option A (stop after phase 4; phases 5–6 as design + one recorded promotion demo). Options B (build 1–3, document 4+) and C (collapse mgmt into dev) rejected with reasons. **Pending Platform engineer decision.**
- **ADR 0011 — The hub is rebuilt per session; `_global` is the only persistent layer.** **Accepted** 2026-12-05. Records the pattern already in the design; a persistent hub would burn ~€290/month on meters that are not demonstrated. Two alternatives rejected (persistent hub; persistent mgmt cluster only).

## Carried forward to later layers

- **`scripts/smoke/wait-for-policy.sh`:** write in phase 2 (not this session); referenced by doc 04 and `bootstrap.md`.
- **`policy/keyvault.rego`:** write in phase 2 along with the other Conftest rules; asserts purge protection on for every Key Vault, per ADR 0003.
- **`policy/profile.rego` and the Azure Policy Deny on `profile = enterprise`:** write in phase 2 (both are called out in the delivery plan now).
- **`scripts/bootstrap/secrets.yaml`:** write in phase 1b (v0.1b), per ADR 0003; one inventory of every secret, one line per entry, `external: true` marker on secrets the engineer sets by hand.
- **`scripts/bootstrap/seed-vault.sh`:** write in **phase 3** (not phase 1b — until then the vaults have no PE and the engineer's laptop has no path to the data plane), per ADR 0003. The script runs from the hub runner, iterates the YAML, creates-if-missing with a random value for platform-generated entries and skips `external: true` entries. Idempotent on later runs. Also supports `--rotate <name>` for scheduled or emergency rotation.
- **Restore test session cost line** (L10-01, carried into L12-08): add a row for the monthly restore test session at €2.50–3.00 per run to the `14-cost-estimate.md` scenarios table when L12 is written.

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

**ADR 0010 — Delivery scope against the €500 budget** is Proposed. Pick A (stop after phase 4, recommended), B (build 1–3, document 4+), or C (collapse mgmt into dev). Flip the ADR to Accepted once chosen.

## ADRs waiting for a decision

ADRs 0001–0009 and 0011 are Accepted. **ADR 0010 (delivery scope) is Proposed** — the only ADR still waiting on an engineer decision; it must be decided before the delivery plan changes.

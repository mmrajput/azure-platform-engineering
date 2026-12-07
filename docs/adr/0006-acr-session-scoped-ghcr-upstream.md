# ADR 0006 — ACR stays session-scoped; ghcr.io is the persistent upstream

- **Status:** Accepted
- **Decided by:** Mahmood Rajput, 2026-12-04
- **Applies to:** L6 (platform services), [`08-deployment-workflow.md`](../architecture/08-deployment-workflow.md) ("Images from ACR only"), [`11-security.md`](../architecture/11-security.md) (supply-chain row), [`14-cost-estimate.md`](../architecture/14-cost-estimate.md) (ACR line)

Revised 2026-12-07.

**Terminology note (ADR 0012), 2026-12-07:** read "Demo" / "Demo-scope" as "Base Edition" / "Base Edition scope"; the profile-based design is replaced after ADR 0012.

## Decision

**ACR Premium stays session-scoped**, created and destroyed with `hub/02-shared`: €0 between sessions, about €0.07/hour while a session runs (Azure Pricing Calculator, 26 November 2026). **`ghcr.io/<owner>/<repo>` is the persistent canonical store** — the `release-images` workflow pushes every third-party and workload image there once per upstream tag, signed and attested. The per-session `after_hook` on `hub/02-shared` rehydrates ACR from ghcr.io with `oras cp -r` for images and `cosign copy` for signatures; nothing is re-signed, nothing is pulled from Docker Hub.

**AKS still pulls only from ACR.** The Azure Policy "images from ACR only" rule is untouched; ghcr.io is not a cluster pull source. This ADR changes the rehydration path, not the runtime path.

Short summary: *"ACR is session-scoped to keep ~€45/month off the budget. Images live signed and attested in ghcr.io — free for a public repo — and every session copies them into the session ACR with `oras cp` and `cosign copy`. No Docker Hub pull per session, no re-signing, no rate-limit."*

The five rejected alternatives — keeping Docker Hub as the per-session upstream, moving ACR Premium persistent, splitting ACR tier, pointing AKS at ghcr.io directly, ACR Connected Registry — each break one of: cost, Docker Hub rate limits, ACR-Premium-only features on Basic, the "images from ACR only" policy, or Demo-scope.

## Consequences

- **Code impact (phase 3, `release-images` workflow in phase 1b):** `release-images` gains a push to ghcr.io alongside ACR; `hub/02-shared`'s `after_hook` switches from `az acr import` to `oras cp -r` + `cosign copy` from ghcr.io; `gitops/images.lock` records both upstream and ghcr.io digests (the same value — `oras cp` preserves it — but writing both makes lineage greppable). Signing is unchanged: keyless Cosign with the workflow's GitHub OIDC identity, Kyverno verifies issuer and subject.
- **Budget:** net €0. ACR Premium stays at €0.07/hour session-scoped; ghcr.io is free for a public repo; the workflow adds ~2 minutes inside the free Actions tier.
- **Reversible:** moving to persistent ACR later is a Terragrunt move from `hub/02-shared` to `_global/foundation` plus `prevent_destroy`. Dropping ghcr.io is deleting the push step.

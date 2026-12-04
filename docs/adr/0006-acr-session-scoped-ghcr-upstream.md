# ADR 0006 — ACR stays session-scoped; ghcr.io is the persistent upstream

- **Status:** Accepted
- **Decided by:** engineer, 2026-12-04
- **Applies to:** L6 (platform services), [`08-deployment-workflow.md`](../architecture/08-deployment-workflow.md) ("Images from ACR only"), [`11-security.md`](../architecture/11-security.md) (supply-chain row), [`14-cost-estimate.md`](../architecture/14-cost-estimate.md) (ACR line)

## Background

The 2026-11 critical review flagged two real problems with the current design:

1. **ACR Premium rebuilt every session mirrors and re-signs images every time.** With Docker Hub as the upstream for most third-party images (ArgoCD, Kyverno, Prometheus, Alloy, cert-manager), every session hits Docker Hub's anonymous-pull rate limit (100 pulls per 6 hours per IP). A NAT Gateway's egress IP is shared across every spoke in the VNet, so one session's imports can rate-limit the next.
2. **ACR Premium at ~€45/month in the persistent layer would be the second-largest always-on line in the Demo**, after Log Analytics. That breaks the €500 hard limit.

Both are variants of the same question: what is persistent, what is session-scoped, and how does the session-scoped ACR get hydrated quickly without hitting Docker Hub?

## Decision

**ACR Premium stays session-scoped, created and destroyed with `hub/02-shared`.** Zero cost between sessions, about €0.07/hour while a session runs (price from the Azure Pricing Calculator, 26 November 2026).

**`ghcr.io/<owner>/<repo>` is the persistent canonical store.** The `release-images` workflow copies every third-party image and every workload image, signed and attested, into ghcr.io once per upstream tag. The session's `hub/02-shared` `after_hook` then copies from ghcr.io into the session ACR using `oras cp -r` for images and `cosign copy` for signatures and attestations. Signatures travel with the images; nothing is re-signed per session.

**AKS still pulls only from ACR.** The Azure Policy add-on's "images from ACR only" rule is untouched; ghcr.io is not a cluster pull source. The ADR changes the *rehydration* path, not the *runtime* path.

## Why not the alternatives

| Alternative | Why rejected |
| --- | --- |
| **A — Keep Docker Hub as the upstream for session rebuilds** (current) | Slow per session (10–20 images × network round-trip), rate-limited, visibly flaky during live demos |
| **B — Move ACR Premium to the persistent layer** | ~€45/month always-on; blows through the €500 budget on its own if the project runs a year. Also exposes a persistent attack surface for an asset the project otherwise destroys nightly |
| **C — Move ACR Basic to the persistent layer, promote to Premium per session** | ACR tier changes are fast (seconds) but the private endpoint, geo-replication and trust policies are Premium-only features and can't exist on Basic — a tier change would mean re-creating those on every session anyway |
| **D — Point AKS at ghcr.io directly** | Breaks the Azure Policy "images from ACR only" rule; breaks the private-endpoint posture; and ghcr.io is a public registry outside the platform's control plane. Rejected |
| **E — Use ACR Connected Registry** | Overkill for a Demo and only available on Premium |

## The flow

```
Upstream (Docker Hub, quay.io, mcr.microsoft.com, ghcr.io)
  │
  │ once per upstream tag, in the release-images workflow:
  │   oras cp <upstream>@<digest> ghcr.io/<owner>/<repo>:<tag>@<digest>
  │   trivy image … && syft … && cosign sign --oidc …
  │
  ▼
ghcr.io/<owner>/<repo> (persistent; signed, attested)
  │
  │ per session, in hub/02-shared after_hook on the hub runner:
  │   oras cp -r ghcr.io/...@<digest> <session-acr>.azurecr.io/...@<digest>
  │   cosign copy       ghcr.io/...@<digest> <session-acr>.azurecr.io/...@<digest>
  │
  ▼
<session-acr>.azurecr.io (session-scoped Premium; pulls by AKS)
```

Session rehydration runs in parallel per image, over Azure's ghcr.io path which has no rate limit and no NAT-egress contention. Expected session import time drops from minutes (Docker Hub, serial) to seconds (ghcr.io, parallel).

## Cost impact

| Line | Before this ADR | After this ADR | Why |
| --- | --- | --- | --- |
| ACR Premium (session-scoped, Demo) | €0.07/hour | €0.07/hour | Unchanged — session-scoped was already the design |
| ACR Premium (persistent, Enterprise option that we never deploy) | €44.88/month | removed from scope for the Demo | Not a Demo cost line |
| ghcr.io storage and bandwidth | €0 | €0 | Free for public repositories; the platform repository is public |
| `release-images` workflow minutes | ~10 min per upstream release | ~12 min per upstream release (adds `oras cp` and `cosign copy` into ghcr.io) | Marginal; GitHub Actions free-tier covers it (public repo) |

No change to the €1.27/hour figure in [`14-cost-estimate.md`](../architecture/14-cost-estimate.md). The ghcr.io line is added to the "Persistent layer between sessions" paragraph as €0.

## Consequences

- **Code impact (phase 3, `release-images` workflow in phase 1b):** the `release-images` workflow gains a second push target (ghcr.io alongside ACR, during the one-time canonical build; later sessions only re-run the ACR copy path). `hub/02-shared`'s `after_hook` changes from `az acr import` (which pulls from Docker Hub) to `oras cp -r` + `cosign copy` (which pulls from ghcr.io). `gitops/images.lock` now records both the upstream digest and the ghcr.io digest (they are the same digest — `oras cp` preserves it — but writing both makes the lineage greppable).
- **Signing is unchanged.** Keyless Cosign still signs with the workflow's GitHub OIDC identity; Kyverno still verifies issuer and subject. Signatures are stored alongside the image in ghcr.io and copied into ACR with `cosign copy`.
- **Air-gapped parity.** The ghcr.io canonical store is one more "known-good" artefact store the Enterprise air-gapped roadmap (`17-roadmap-extensions.md`) can mirror from; a disconnected site would replace `oras cp ghcr.io` with `oras cp <air-gap-registry>` in one place.
- **Budget:** net €0. ACR Premium stays at €0.07/hour session-scoped; ghcr.io is free; the workflow adds ~2 minutes which is inside the free Actions tier.
- **Reversible:** moving to persistent ACR later is a Terragrunt move from `hub/02-shared` to `_global/foundation` plus a `prevent_destroy`. Moving ghcr.io off is deleting the push step.

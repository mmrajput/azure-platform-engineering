# ADR 0012 — Next.js Storefront as the Platform's Second Workload

**Status:** Proposed  
**Date:** 2026-12-08  
**Requirement IDs:** FR-10, NFR-04  
**Author:** platform team

---

## Context

Saleor is a headless e-commerce platform. The current design deploys the Saleor API, Celery worker,
Celery beat, dashboard, and migration Job (see `10-workload-contract.md`), but no shopper-facing
storefront. FR-10 requires the platform to run a complete e-commerce application — storefront, API,
and workers — as the reference workload. Without a storefront, FR-10 is unmet and the platform
cannot demonstrate cacheable catalogue pages or live cart and checkout paths (NFR-04).

The storefront is the platform's second workload. It exercises the same supply-chain, GitOps and
routing primitives as the Saleor API, and adds a caching workload that proves the AGC → Front Door
edge path.

This ADR decides five design points that must be settled before phase 4 begins.

---

## Decision point 1 — Hosting

**Decision:** Next.js storefront deployed on AKS as a Kubernetes Deployment, alongside the Saleor
API in the same cluster.

**Rejected: Vercel.** Vercel is the natural host for Next.js and would simplify deployment, but it
introduces a dependency on a third-party PaaS outside the platform's control, outside the hub-and-
spoke network, and outside the supply-chain model (images are built and deployed by Vercel, not
signed by the platform CI). It cannot satisfy FR-10's requirement that the platform itself builds
and signs the workload image. It also adds an external egress path that bypasses AGC and the
NSG model.

AKS hosting keeps the storefront inside the platform boundary: same cluster, same GitOps path,
same Kyverno image-admission policy, same AGC ingress. No new Azure resource is needed in Base
Edition.

---

## Decision point 2 — Supply chain (CI, image, signing)

**Decision:** The storefront image is built by the platform's `release-images` workflow, identical
to the Saleor API path: Trivy scan, SBOM attestation, keyless Cosign signing, pushed to ACR by
digest. Kyverno verifies the signature at admission.

The storefront has no application repository in this project (same constraint as Saleor). The
`release-images` workflow imports a tagged upstream `ghcr.io/vercel/next.js` base image — or the
`saleor/storefront` image if Saleor publishes one — scans, signs and attests it. If the upstream
does not publish a suitable image, the workflow builds from a pinned `Dockerfile` in this
repository's `gitops/workloads/storefront/` directory.

This satisfies FR-02 (platform owns the scan/sign/promote workflow) and FR-10 (image built and
signed by platform CI).

---

## Decision point 3 — Build-time vs runtime configuration

**Problem:** Next.js compiles `NEXT_PUBLIC_*` environment variables into the JavaScript bundle at
build time. If build-time values are used, a separate image must be built for each environment,
which breaks the platform's "build once, promote the same digest" supply-chain model (ADR 0006).

**Decision:** Use Next.js in **standalone output mode with server-side rendering (SSR)**. In
standalone mode, environment variables that are not prefixed `NEXT_PUBLIC_` are read at container
start from the process environment, not baked into the bundle. The same image runs in dev and
prod; environment-specific values (Saleor API URL, channel slug) are injected as Kubernetes
environment variables from a ConfigMap and, where secret, from Key Vault via the Secrets Store
CSI driver.

`NEXT_PUBLIC_*` variables are reserved for values that are identical across all environments
(e.g., the Saleor GraphQL schema version). Any value that differs between dev and prod must use a
server-side environment variable, not `NEXT_PUBLIC_`.

This aligns with ADR 0006 (promote by digest change, not by rebuild) and FR-04 (secrets from
Key Vault, not baked into images).

---

## Decision point 4 — Routing, allowed hosts, and CORS

**Decision:** The storefront is served through Application Gateway for Containers via a Gateway
API `HTTPRoute` on its own public FQDN (e.g., `store.<domain>`). The Saleor API is served on a
separate FQDN (e.g., `api.<domain>`).

Because the storefront's browser-side JavaScript calls the Saleor API on a different origin,
the Saleor API must set `CORS_ALLOWED_ORIGINS` to include the storefront's public FQDN. The
storefront's server-side calls to the Saleor API (for SSR page rendering) go directly to the
in-cluster Saleor API service, bypassing AGC, so they are not subject to CORS.

The Saleor API's `ALLOWED_HOSTS` must include both the API's public FQDN and the storefront's
in-cluster service name if it proxies health checks through it. The AGC `HTTPRoute` for the
storefront must set appropriate `X-Forwarded-*` headers and the storefront must respect
`NEXT_PUBLIC_STOREFRONT_URL` for canonical URL generation.

These settings are captured in the storefront's Helm values and noted in `10-workload-contract.md`
alongside the existing Django-behind-AGC contract.

---

## Decision point 5 — Caching and scaling

**Base Edition:**
- Catalogue pages (`/product/*`, `/category/*`): rendered server-side with `Cache-Control:
  s-maxage=300, stale-while-revalidate=600` headers. AGC does not cache; in Base Edition the
  browser cache and any client-side CDN the engineer uses during testing absorb repeated requests.
- Cart and checkout (`/cart`, `/checkout/*`): live, session-specific, `Cache-Control: no-store`.
- Scaling: a single HPA on the storefront Deployment, targeting 60% CPU. Minimum 1 replica in
  dev; minimum 2 replicas in prod (within the existing node pool — no new nodes required at
  Base Edition's 50 req/s target from NFR-04).

**Enterprise Edition:**
- Front Door Premium is added as the global edge. Cache rules match `/product/*` and
  `/category/*` paths and respect the `s-maxage` header. Cart and checkout paths are excluded
  from caching by rule.
- Automatic Persisted Queries (APQ) must be enabled on the Saleor API (`apq_enabled = true`
  in the Helm values) so that catalogue GraphQL requests become GET requests that Front Door
  can cache (see SA-41 in the triage).
- KEDA and the cluster autoscaler handle traffic above the HPA floor.

---

## Base Edition running cost

No new Azure resources. The storefront runs as an additional Deployment in the existing AKS
cluster. At Base Edition scale (50 req/s, NFR-04) the two storefront pods fit within the existing
node pool's headroom. Session cost impact: negligible (< €1/session). Source: 14-cost-estimate.md
(2026-12-08).

---

## Effect on Enterprise Edition

- Front Door Premium (already an Enterprise Edition component in `enterprise-components.md`) gains
  cache rules for the storefront's catalogue paths.
- APQ must be enabled on the Saleor API when Front Door is added (noted in SA-41 outcome).
- The storefront Deployment's HPA floor may be raised in Enterprise Edition `env.hcl` without a
  module change.
- No new Enterprise Edition component is introduced by this ADR.

---

## Options considered

| Option | Hosting | Supply chain | Config | Verdict |
| --- | --- | --- | --- | --- |
| A (recommended) | AKS Deployment | Platform CI, signed, promoted by digest | SSR runtime env vars | Aligns with FR-10, FR-02, ADR 0006 |
| B | Vercel | Vercel build, not signed by platform | Vercel env UI | Rejected: outside platform boundary, breaks supply chain |
| C | AKS, build per environment | Platform CI, one image per env | Build-time `NEXT_PUBLIC_*` | Rejected: breaks "build once, promote same digest" |

---

## Consequences

- Phase 4 gains a storefront Deployment, HPA, HTTPRoute, and CORS config in the Saleor Helm
  values. These are added to the phase-4 scope in `19-portfolio-delivery-plan.md` as "pending ADR"
  until this ADR is accepted.
- `10-workload-contract.md` lists the storefront as a second reference workload, "pending ADR".
- The phase-4 smoke test must include: storefront loads catalogue page over HTTPS, adds an item
  to cart, and reaches the checkout page (FR-10 verified-by).
- SA-41 (APQ for Front Door caching) is linked: APQ must be enabled when Front Door is added.

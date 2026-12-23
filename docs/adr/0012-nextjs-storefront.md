# ADR 0012 — Next.js Storefront as the Platform's Second Workload

- **Status:** Accepted
- **Decided by:** Mahmood Rajput, 2026-12-08
- **Applies to:** [`10-workload-contract.md`](../architecture/10-workload-contract.md) (storefront contract), [`19-delivery-plan.md`](../architecture/19-delivery-plan.md) (phase-4 scope)
- **Requirement IDs:** FR-10, NFR-04

Revised 2026-12-08: wording shortened; decision unchanged.
Revised 2026-12-22: shortened to Decision and Consequences; decision unchanged.

## Decision

Saleor is headless, so without a storefront FR-10 (a complete e-commerce application as the reference workload) is unmet and NFR-04 cannot show cacheable catalog pages beside live cart and checkout paths. The platform adds a Next.js storefront as a second workload:

1. **Hosting:** a Deployment on AKS beside the Saleor API, behind the same GitOps path, Kyverno admission policy and Application Gateway for Containers (AGC) ingress. Vercel was rejected: it sits outside the platform boundary and the supply-chain model, cannot satisfy FR-10's requirement that platform CI builds and signs the image, and adds an egress path that bypasses AGC and the NSG model.
2. **Supply chain:** the `release-images` workflow handles the storefront like the Saleor API: Trivy scan, SBOM attestation, keyless Cosign signing, push to ACR by digest, Kyverno signature check at admission. There is no application repository. The workflow imports a tagged upstream image (`saleor/storefront` if published) or builds from a pinned `Dockerfile` in `gitops/workloads/storefront/`. This satisfies FR-02 and FR-10.
3. **Configuration:** Next.js standalone output with server-side rendering. Variables without the `NEXT_PUBLIC_` prefix are read at container start, so one image runs in dev and prod (build once, promote the same digest, [ADR 0006](0006-acr-session-scoped-ghcr-upstream.md)). The Saleor API URL and channel slug come from a ConfigMap; secrets come from Key Vault through the Secrets Store CSI driver. `NEXT_PUBLIC_*` is reserved for values identical in every environment. A build per environment was rejected because it breaks the same-digest rule.
4. **Routing:** the storefront has its own public FQDN (`store.<domain>`) through a Gateway API `HTTPRoute`; the API has `api.<domain>`. The Saleor API sets `CORS_ALLOWED_ORIGINS` to the storefront FQDN and `ALLOWED_HOSTS` to its public FQDN and the storefront's in-cluster service name. Server-side rendering calls the in-cluster API service directly. The storefront sets `NEXT_PUBLIC_STOREFRONT_URL`. All of this goes in the storefront Helm values and `10-workload-contract.md`.
5. **Caching and scaling (Base Edition):** catalog pages (`/product/*`, `/category/*`) send `Cache-Control: s-maxage=300, stale-while-revalidate=600`; AGC does not cache, so the browser absorbs repeats. Cart and checkout (`/cart`, `/checkout/*`) send `no-store`. One HPA targets 60% CPU, with a minimum of 1 replica in dev and 2 in prod, inside the existing node pool at the NFR-04 target of 50 requests per second.

Enterprise Edition adds Front Door Premium as the edge, with cache rules for the catalog paths and none for cart and checkout. APQ must be on in the Saleor API (`apq_enabled = true`) so catalog GraphQL requests become cacheable GET requests (SA-41). KEDA and the cluster autoscaler handle traffic above the HPA floor. No new Enterprise Edition component is introduced.

Running cost: no new Azure resources. The storefront fits in the existing node pool, so the session cost impact is under €1 (source: 14-cost-estimate.md, 2026-12-08).

## Consequences

- Phase 4 gains a storefront Deployment, HPA, `HTTPRoute` and CORS config in the Saleor Helm values, added to the phase-4 scope in `19-delivery-plan.md`.
- `10-workload-contract.md` lists the storefront as a second reference workload.
- The phase-4 smoke test covers: catalog page loads over HTTPS, an item is added to the cart, and the checkout page is reached (FR-10).
- SA-41 is linked: enable APQ when Front Door is added. The storefront HPA floor can be raised in Enterprise Edition `env.hcl` without a module change.

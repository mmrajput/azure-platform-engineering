# Workload Contract

The platform is application-agnostic. It does not know or care what language a workload is written in. Anything that ships as a container image and a Helm chart runs on it unchanged, whether that is Java, Python, Go, C#, Node or anything else.

Saleor is the reference workload, not the point of the design. It was chosen because it exercises the platform properly: an HTTP service, background workers, scheduled jobs, PostgreSQL, Redis and object storage. Replacing it with a client application changes the Helm release and nothing else.

## What an application must provide

| Requirement | Why the platform needs it |
| --- | --- |
| OCI container image, pushed to ACR, referenced by digest and signed | Kyverno admits signed images from ACR only |
| Helm chart, with values per environment | ArgoCD deploys Helm releases; promotion is an image digest change |
| Liveness and readiness probes | Rolling updates, PodDisruptionBudgets and autoscaling depend on them |
| Configuration from environment variables or mounted files | Secrets arrive from Key Vault through the Secrets Store CSI driver; nothing is baked into the image. A workload that reads secrets from environment variables gets them through the driver's sync to a Kubernetes Secret (`secretObjects`) |
| Resource requests and limits | Scheduling, the cluster autoscaler and KEDA need them |
| Runs as non-root with no privileged capabilities | Azure Policy and Kyverno reject anything else |
| Prometheus metrics endpoint, logs to stdout | kube-prometheus-stack scrapes metrics; Alloy ships stdout to Loki |
| A Gateway API HTTPRoute for anything served publicly | Ingress is Application Gateway for Containers via Gateway API |
| Database migrations as a separate step | Run as an ArgoCD PreSync hook Job with `hook-weight: "-1"` and `hook-delete-policy: BeforeHookCreation`, never at container start, so several replicas never migrate at once (Saleor-specific migration and seed-data design: [ADR 0008](../adr/0008-saleor-migrations-and-seed-data.md)) |

The platform requires no particular language, framework, build tool, ORM or application server. Image builds normally live in the application's own repository and workflow; the platform's only interface is the resulting image and chart.

**Saleor specifically:** Saleor publishes images but no maintained Helm chart, and there is no application repository in this project. So the platform carries two things for it: the `release-images` workflow, which imports an upstream Saleor tag, scans, signs and attests it like an in-house build, and its own chart in `gitops/workloads/saleor/chart/` (API, Celery worker, Celery beat, dashboard, and the migration Job). Writing that chart is its own epic in phase 4.

**Next.js storefront (pending ADR):** Saleor is headless; a Next.js storefront is the platform's second reference workload, deployed on AKS alongside the Saleor API. It is added in phase 4 once [ADR 0012](../adr/0012-nextjs-storefront.md) is accepted. See ADR 0012 for hosting, supply-chain, runtime configuration, AGC routing, CORS, and caching decisions. The phase-4 smoke test must cover: storefront loads catalogue over HTTPS, adds to cart, reaches checkout (FR-10).

### Ingress contract for Django behind AGC (Saleor)

Application Gateway for Containers terminates TLS and forwards to the pod over HTTP with the `X-Forwarded-*` headers. A Django app behind that needs four settings right or the dashboard login returns 403 CSRF:

| Django setting | Value in the Saleor Helm values | Why |
| --- | --- | --- |
| `ALLOWED_HOSTS` | The public FQDN plus the in-cluster service name (`saleor-api.saleor.svc`) | Django drops requests whose `Host` header is not listed; the health probe from AGC uses the service name |
| `CSRF_TRUSTED_ORIGINS` | `https://<public-fqdn>` (scheme included) | Django 4+ requires the scheme-prefixed origin; AGC terminates TLS so the browser-side origin is `https://` while the pod sees HTTP |
| `SECURE_PROXY_SSL_HEADER` | `("HTTP_X_FORWARDED_PROTO", "https")` | Tells Django the request was HTTPS before AGC decrypted it; otherwise `request.is_secure()` returns False and `SECURE_SSL_REDIRECT` loops |
| Trusted proxy IPs | The AGC subnet CIDR (from the `ingress` stack output) | So `X-Forwarded-For` is accepted only from the gateway, not spoofable by a pod |

Any Django workload adopting this platform inherits this contract; it is not Saleor-specific but Saleor is the first consumer. The phase-4 smoke test exercises the dashboard login path end to end (TLS, CSRF, static assets) and fails the apply if it returns anything other than 200.

**Static files in Base Edition:** the Saleor chart runs `python manage.py collectstatic` in the image build (the `release-images` workflow adds the step), and serves the files from the container with WhiteNoise (`whitenoise.middleware.WhiteNoiseMiddleware` already in Saleor's middleware list). No `django-storages`, no Blob-backed static bucket, no CDN; those are the Enterprise Edition upgrade (Blob with static website hosting or Front Door, driven by cost and traffic). Baking the files into the image keeps the Base Edition chart self-contained and keeps the pod startup under 10 seconds.

**APQ and Front Door caching (Enterprise Edition):** GraphQL API requests use POST by default. HTTP caches — including Front Door Premium — cannot cache POST responses. When the Front Door Premium Enterprise Edition component is added, Automatic Persisted Queries (APQ) must be enabled on the Saleor API (`apq_enabled = true` in the Saleor Helm values). APQ converts repeated catalogue queries to GET requests with a hash parameter; Front Door can then cache GET responses that match the catalogue path rules (`/product/*`, `/category/*`). Without APQ the edge cache is bypassed entirely and every catalogue request lands on PostgreSQL. Cart and checkout paths send mutations and are always POST — they must be excluded from Front Door cache rules regardless of APQ. See ADR 0012 §decision point 5 for the cache-rule configuration.

## Data services

PostgreSQL Flexible Server is the default and the only engine built now. It is not a platform assumption. Every managed data service is one Terraform module behind the same contract:

- a private endpoint in the consuming spoke, with its privatelink zone linked to the hub
- Entra ID authentication with the workload's managed identity by default; a password in Key Vault only where the workload's driver cannot use Entra ID tokens, recorded in an ADR (see [Security](11-security.md)); never credentials in Git or a Helm value
- public network access denied, enforced by policy at mg-landingzones
- a backup policy and a stated recovery target
- an output the Helm release consumes as a secret reference

Creating the database roles for workload identities is a data-plane call, so the `postgres` stack runs on the hub runner (see [Deployment Workflow](08-deployment-workflow.md)).

When the Azure Managed Redis Enterprise Edition component is added, Redis follows the same contract as the other managed data services. Its default clustering policy needs a cluster-aware client. Celery, which Saleor uses as its task queue, does not support Redis Cluster, so Saleor's instance must use the **non-clustered** (single-endpoint) policy. On Azure Managed Redis the non-clustered policy is only available on the **Balanced** and **Memory Optimized** tiers; the Flash and Compute Optimized tiers are clustered-only. That lifts the Enterprise Edition Redis floor from "small Standard tier" to **Balanced B10 (minimum)** — the add-on cost line in [Cost Estimate](14-cost-estimate.md) reflects this. Check the client and the tier for every new workload. In Base Edition, Redis runs in-cluster, deployed by ArgoCD as part of the workload's Helm values, so no Terraform stack is involved and no Managed Redis cost applies. In-cluster Redis has no AOF or RDB persistence; a workload that treats the cache or queue as durable loses tasks on pod restart. Enable AOF in the Helm values or use the Azure Managed Redis Enterprise Edition component for a durable queue (FR-08).

### Which engine for which data

| Data | Engine | Edition |
| --- | --- | --- |
| Relational data: orders, prices, stock, customers | PostgreSQL tables with columns, constraints and foreign keys | Base Edition |
| Documents and data whose shape varies: product attributes, metadata, settings | PostgreSQL `jsonb` columns with GIN indexes. Saleor already stores attributes and metadata this way | Base Edition |
| Key-value data | PostgreSQL `jsonb` or the `hstore` extension | Base Edition |
| Vector search for AI features | PostgreSQL with the `pgvector` extension, allow-listed on the server | Enterprise Edition component; added with the first AI feature |
| Geodata: store locations, delivery zones | PostgreSQL with PostGIS | Enterprise Edition component; added when a workload needs it |
| Cache and task queue | Redis only; PostgreSQL is too slow for this | Base Edition |
| Logs, metrics, events | Loki, Prometheus, or OneLake in the [Data Platform](15-data-platform.md); never the shop database | Base Edition |
| Writes in several regions at once, very high write volumes one server cannot take, or guaranteed single-digit-millisecond reads at any scale | Azure Cosmos DB, behind its own module | Enterprise Edition component; only when one of these three needs is shown |

**Why PostgreSQL first:** one engine covers relational, document, key-value, vector and geodata, so there is one backup design, one private endpoint, one identity model and one set of skills. Document and table data can also be joined in one transaction, which a separate NoSQL store cannot do.

**Rules for `jsonb`:** relational data stays in columns, never hidden in JSON, because JSON gives up constraints and foreign keys. Keep documents small: an update rewrites the whole document, so large documents that change often cost write throughput and storage. Index only the paths that queries filter on.

A workload needing MySQL, Azure SQL or Cosmos DB gets a new module following that contract. Clusters, networking, ingress, GitOps, policy, observability and the delivery pipeline do not change. Supporting a second engine is a module, not a platform migration.

This is the design question the section exists to answer: a team arrives with a Java service backed by MySQL, so what has to change? One Helm release and one Terraform module.

# Deployment Workflow: Terragrunt, ArgoCD and GitHub

How a change reaches Azure and Kubernetes. Terragrunt owns everything behind the Azure API and pushes changes once after a merge. ArgoCD owns everything behind the Kubernetes API and pulls changes from Git continuously. GitHub is where both start: every change is a pull request, and the merge is the deployment.

The Terragrunt setup is in [Infrastructure as Code](05-iac-terragrunt.md), what is deployed where in [Deployment Control](06-deployment-control.md), and the checks in [Testing](07-testing.md).

## Ownership

Every object has exactly one owner. Two tools managing the same object fight forever, each undoing the other's changes.

| Owner | Owns | How changes reach the target |
| --- | --- | --- |
| Terragrunt | VNets, AKS clusters, PostgreSQL, Key Vault, ACR, the Application Gateway for Containers resource with its frontend and subnet association, managed identities and federated credentials, role assignments | Push: the apply workflow runs `terragrunt apply` once, after a merge to `main` |
| ArgoCD | Add-ons (cert-manager, Kyverno, ALB controller, Alloy, the monitoring stack), namespaces, ServiceAccounts, Gateways and HTTPRoutes, workloads | Pull: ArgoCD watches `gitops/` on `main` and keeps every cluster matching it, correcting drift itself |

Application Gateway for Containers runs in its "bring your own deployment" mode: Terraform creates the gateway, and the ALB controller only configures routes on it. A controller that creates Azure resources itself can be deleted before it cleans them up, and those resources keep billing.

Terragrunt touches the Kubernetes API in exactly two places, because ArgoCD cannot install itself or discover clusters it has not been told about:

| Exception | Stack | What it creates |
| --- | --- | --- |
| Bootstrap | `hub/03-mgmt-cluster` | ArgoCD (Helm release), the root Application and the management cluster's own cluster secret (`env: mgmt`), once. Later changes to the release are ignored by Terraform; ArgoCD upgrades itself from `gitops/root/argocd.yaml` |
| Cluster registration | `<env>/argocd-registration` | The ArgoCD cluster secret for that spoke, carrying Azure values as annotations and add-on switches as labels, plus ArgoCD's role assignment on the spoke cluster |

```mermaid
flowchart TB
    subgraph REPO[GitHub repository]
        direction LR
        TF[terraform/live<br/>Azure resources as code]
        GO[gitops/<br/>Kubernetes objects as code]
    end

    GHA[GitHub Actions<br/>Terragrunt plan and apply]
    ARGO[ArgoCD on the mgmt cluster<br/>reconciles continuously]
    AZ[(Azure resources<br/>AKS, PostgreSQL, Key Vault)]
    K8S[(Kubernetes objects<br/>add-ons, workloads per cluster)]

    TF -->|merge triggers| GHA --> AZ
    GO -->|pulled by| ARGO --> K8S
    GHA -->|registers cluster| ARGO
    K8S -.->|Workload Identity at runtime| AZ

    classDef tg fill:#efedff,stroke:#7c3aed
    classDef cd fill:#e1f5ee,stroke:#0f6e56
    class TF,GHA,AZ tg
    class GO,ARGO,K8S cd
```

## The bridge: cluster secrets with annotations and labels

Kubernetes objects need Azure values that only exist after an apply: the Key Vault name, a workload identity's client ID, the gateway's ID. These are never copied from Terraform output into YAML. Each spoke's `argocd-registration` stack writes them as annotations on the ArgoCD cluster secret, and ApplicationSets read them into Helm values. Labels on the same secret switch add-ons on per cluster. This is the GitOps Bridge pattern.

```hcl
# terraform/modules/argocd-registration/main.tf (excerpt)
# Registers one spoke cluster with ArgoCD on the management cluster.
# The kubernetes provider points at the mgmt cluster, so this stack runs on
# the hub runner.

resource "kubernetes_secret_v1" "cluster" {
  metadata {
    name      = "cluster-${var.env}"
    namespace = "argocd"
    labels = merge(
      {
        "argocd.argoproj.io/secret-type" = "cluster"   # tells ArgoCD this is a cluster
        env                              = var.env
        edition                          = var.edition
      },
      # One switch per add-on, e.g. addon-kyverno = "true". The list comes from env.hcl.
      { for addon in var.addons : "addon-${addon}" => "true" }
    )
    # Everything Kubernetes needs to know about Azure, in one place.
    annotations = merge(
      {
        keyvault_name    = var.keyvault_name
        tenant_id        = var.tenant_id
        acr_login_server = var.acr_login_server
        alb_id           = var.alb_id
      },
      # One client ID per workload identity, e.g. wi_saleor = "...".
      # The workload list comes from env.hcl; the module knows no application.
      { for name, id in var.workload_identity_client_ids : "wi_${name}" => id }
    )
  }

  data = {
    name   = var.cluster_name
    server = var.cluster_api_server
    # ArgoCD authenticates to the private AKS API with its own workload identity.
    config = jsonencode({
      execProviderConfig = {
        command    = "argocd-k8s-auth"
        args       = ["azure"]
        apiVersion = "client.authentication.k8s.io/v1beta1"
      }
      tlsClientConfig = { caData = var.cluster_ca_certificate }
    })
  }
}

# ArgoCD's identity may manage the spoke cluster, and nothing else.
resource "azurerm_role_assignment" "argocd_on_spoke" {
  scope                = var.cluster_id
  role_definition_name = "Azure Kubernetes Service RBAC Cluster Admin"
  principal_id         = var.argocd_principal_id
}
```

The workload identity itself (managed identity plus federated credential) is created by Terragrunt. The ServiceAccount that uses it is created by ArgoCD. The namespace and ServiceAccount name are the contract between the two, and they are declared once, in `env.hcl`.

The exact exec-provider stanza — including every `AZURE_*` env var, the ArgoCD version pin and the smoke test — lives in [ADR 0004](../adr/0004-argocd-exec-provider-auth.md). The exec-provider options for AKS have changed between releases, so a minor bump re-runs the smoke test and a major bump needs a re-read of the ADR.

## Private API names across VNets

ArgoCD and the hub runner reach every spoke's private API server from the hub VNet, so they must resolve its private name. By default AKS links its private DNS zone only to the cluster's own VNet. Instead, `hub/01-network` creates the `privatelink.<region>.azmk8s.io` zone, linked to every VNet (hub and all spokes), and each cluster is created with that zone's ID.

**Ordering (single source of truth).** All of the following must be true **before** `az aks create` for any cluster, and Terragrunt dependency blocks enforce it:

1. The zone `privatelink.<region>.azmk8s.io` exists in `hub/01-network`.
2. The zone is linked to the VNet that will hold the new cluster (the hub's own link is created in the same stack; each spoke's link is created by its `network` stack, which depends on `hub/01-network`).
3. The cluster's user-assigned identity holds **Private DNS Zone Contributor** on the zone (so it can register the API server's `A` record) and **Network Contributor** on its node subnet.

Both role assignments are part of the `aks` module and its tests. A missing one fails cluster creation with a cryptic "`private dns zone` not accessible" error at the 10-minute mark; the tests catch it in the `plan` output before an apply ever starts.

**Teardown.** The cluster is destroyed before its role assignments are removed, so the API server's `A` record is cleaned up by AKS before the identity loses write access. If a cluster is force-deleted (resource group wipe) the stale `A` record is removed by `scripts/smoke/down.sh` as part of the standard teardown, so re-registration on the next session is not blocked.

## App of apps

The root Application is the only one created outside Git. It points at `gitops/root/`, and everything else is defined below it.

```text
gitops/
├── root/                          # the root Application points here
│   ├── argocd.yaml                # ArgoCD manages its own upgrades
│   ├── projects.yaml              # AppProjects: platform and workloads
│   ├── addons/                    # one ApplicationSet per add-on
│   │   ├── cert-manager.yaml  kyverno.yaml  alb-controller.yaml  alloy.yaml
│   │   └── observability.yaml     # kube-prometheus-stack, Loki, Tempo; mgmt cluster only
│   └── workloads.yaml             # ApplicationSet: each workload per environment
├── addons/                        # values per add-on, shared and per environment
│   ├── kyverno/       values.yaml  values-dev.yaml  values-prod.yaml  policies/
│   ├── observability/ values.yaml  dashboards/
│   └── ...
├── images.lock                    # third-party images, pinned by digest, mirrored into ACR
└── workloads/
    └── saleor/
        ├── chart/                 # the platform's own chart for Saleor
        ├── values-dev.yaml        # the image digest dev runs
        └── values-prod.yaml
```

When Terragrunt creates the dev cluster secret with the label `addon-kyverno: "true"`, the Kyverno ApplicationSet's cluster generator matches it and creates the Application for dev. The management cluster carries `env: mgmt` and only the add-ons it needs, so the monitoring stack lands there and nowhere else. A new cluster gets its add-ons without anyone writing YAML, and a removed cluster loses them.

```yaml
# gitops/root/addons/kyverno.yaml
apiVersion: argoproj.io/v1alpha1
kind: ApplicationSet
metadata:
  name: addon-kyverno
  namespace: argocd
spec:
  goTemplate: true
  goTemplateOptions: ["missingkey=error"]
  generators:
    - clusters:
        selector:
          matchLabels:
            addon-kyverno: "true"
  template:
    metadata:
      name: 'kyverno-{{index .metadata.labels "env"}}'
      labels:
        env: '{{index .metadata.labels "env"}}'   # lets teardown find this cluster's Applications
    spec:
      project: platform
      sources:
        - repoURL: https://kyverno.github.io/kyverno
          chart: kyverno
          targetRevision: 3.x.y   # pinned
          helm:
            ignoreMissingValueFiles: true
            valueFiles:
              - $values/gitops/addons/kyverno/values.yaml
              - '$values/gitops/addons/kyverno/values-{{index .metadata.labels "env"}}.yaml'
            parameters:
              # Images come from ACR; the login server arrives from the cluster secret
              - name: global.image.registry
                value: '{{index .metadata.annotations "acr_login_server"}}'
        - repoURL: https://github.com/<owner>/<repo>.git
          targetRevision: main
          ref: values
      destination:
        server: '{{.server}}'
        namespace: kyverno
      syncPolicy:
        automated: { prune: true, selfHeal: true }
        retry:
          limit: 10
          backoff: { duration: 30s, factor: 2, maxDuration: 10m }
        syncOptions: [CreateNamespace=true, ServerSideApply=true, SkipDryRunOnMissingResource=true]
```

The edition label reaches Kubernetes the same way: the cluster secret carries `edition` as a label, so a cluster's Helm values can differ by edition. Today every cluster gets in-cluster Redis; when the Azure Managed Redis stack is added as an Enterprise Edition component, its cluster secret carries `edition = enterprise`, which flips Saleor's Helm values from in-cluster Redis to Azure Managed Redis.

### Images from ACR only

The Azure Policy add-on allows images from ACR only, from the moment a cluster exists, but ArgoCD and every add-on are published on quay.io, ghcr.io and Docker Hub. `gitops/images.lock` lists every third-party image by digest. ACR itself stays session-scoped; the canonical signed-and-attested copy lives in `ghcr.io/<owner>/<repo>` (free for a public repository) and the `after_hook` on `hub/02-shared` copies from ghcr.io into the session ACR with `oras cp -r` and `cosign copy` — no Docker Hub pull per session, no re-signing, signatures travel with the image. The full rationale, the flow and why ACR is not moved to the persistent layer are in [ADR 0006](../adr/0006-acr-session-scoped-ghcr-upstream.md). System namespaces are excluded from the policy, because AKS's own components come from mcr.microsoft.com. Mirroring by digest also brings roadmap item 4, air-gapped delivery, most of the way.

### Kyverno enforcement scope: workloads versus platform

The "signed from the first pod" claim earlier drafts carried was wrong — upstream platform images (ArgoCD, Kyverno, cert-manager, the ALB controller, Alloy, kube-prometheus-stack) are published by their projects and are not signed by *this* platform's `release-images` workflow, so a cluster-wide "verify our signature" rule would block every add-on from starting. Two scopes instead, enforced by namespace selectors on the Kyverno policies:

| Namespace set | Rule | Applies to |
| --- | --- | --- |
| **Workload namespaces** (`saleor`, and any future workload under `gitops/workloads/`) | Image from ACR by digest **and** keyless Cosign signature from `https://token.actions.githubusercontent.com` with our `release-images` subject **and** SBOM attestation **and** SLSA provenance attestation | In-house images built and signed by our pipeline |
| **Platform namespaces** (`argocd`, `kyverno`, `cert-manager`, `azure-alb-system`, `monitoring`, `alloy`, plus every `kube-*` and `gatekeeper-system`) | Image from ACR by digest only | Upstream platform images, mirrored by digest from ghcr.io — our pipeline does not re-sign them |

Both scopes are enforced by Kyverno `ClusterPolicy` objects with explicit `match.any[].resources.namespaceSelector` blocks; platform namespaces carry the label `platform.io/trust: upstream`, workload namespaces carry `platform.io/trust: workload`. A namespace created without either label matches neither policy and is rejected by a third Kyverno policy, so the "default" is "no admission" rather than "silently workload".

Upstream Sigstore signatures (where a project does publish one — e.g. ArgoCD, Kyverno) can be verified as a *stronger* platform-namespace rule in a later phase; today Base Edition trusts the digest mirror, because `oras cp` preserves it from the pipeline-authored `gitops/images.lock` through ghcr.io into the session ACR.

### Ordering between applications

Sync waves order resources inside one Application. They do not order the separate Applications an ApplicationSet generates, so on a fresh cluster the add-ons and workloads start at roughly the same time. The platform handles this in three ways:

- **Everything tolerates missing dependencies.** Retries with backoff and `SkipDryRunOnMissingResource` let an Application whose CRDs are not installed yet wait and try again instead of failing for good.
- **The security baseline does not depend on order.** Kyverno may become ready after the first workload. The Azure Policy add-on for AKS enforces the baseline from the moment the cluster exists (images from ACR only, no privileged containers, Pod Security Standards), and Kyverno adds *workload-namespace* signature and attestation verification once it is running. The scope split is spelled out in the next subsection.
- **Strict ordering, if ever needed,** uses ApplicationSet progressive syncs. Check the feature's status in the pinned ArgoCD version before relying on it.

## Bootstrap order for a fresh session

The `_global` layer already exists. The order matters only within a session; after that, both sides change independently.

```mermaid
flowchart TB
    S0[Persistent layer<br/>resource groups, identities, policy, Log Analytics]
    S1[Hub foundation<br/>GitHub-hosted runner: network, Key Vault PE, ACR + image mirror, hub runner]
    S2[Management cluster<br/>hub runner: AKS, then ArgoCD and the root app, once]
    S3[Root app syncs<br/>ArgoCD: manages itself, monitoring stack on the mgmt cluster]
    S4[Dev spoke<br/>hub runner: network, AKS, ingress, PostgreSQL, identities]
    S5[Cluster registered<br/>hub runner: argocd-registration stack]
    S6[Add-ons and workloads<br/>ArgoCD: ApplicationSets match the new cluster]

    S0 --> S1 --> S2 --> S3 --> S4 --> S5 --> S6

    classDef tg fill:#efedff,stroke:#7c3aed
    classDef cd fill:#e1f5ee,stroke:#0f6e56
    class S0,S1,S2,S4,S5 tg
    class S3,S6 cd
```

1. **Hub foundation.** `01-network` and `02-shared` create the network, the hub Key Vault's private endpoint and DNS-zone link (the vault resource itself is persistent — see [ADR 0003](../adr/0003-persistent-key-vault.md)), ACR, session-scoped private DNS zones and the hub runner; the `02-shared` hook mirrors the images.
2. **Management cluster.** `03-mgmt-cluster` creates the AKS cluster, then installs ArgoCD and the root Application with the Helm provider.
3. **Root app syncs.** ArgoCD takes over its own configuration and installs the monitoring stack on the management cluster.
4. **Dev spoke.** `dev/network`, `dev/aks`, `dev/ingress`, `dev/postgres` and `dev/storage` create the spoke. Connection details and identities go to Key Vault.
5. **Cluster registered.** `dev/argocd-registration` depends on `dev/aks` and `hub/03-mgmt-cluster`, and writes the cluster secret.
6. **Add-ons and workloads.** The ApplicationSets match the dev labels and deploy the add-ons and Saleor. Pods read their secrets from Key Vault through the Secrets Store CSI driver.

Terragrunt's dependency blocks enforce steps 1, 2, 4 and 5. Steps 3 and 6 happen by themselves once ArgoCD sees the change.

## How GitHub ties it together

Three kinds of change, each with its own path.

```mermaid
flowchart LR
    subgraph INFRA[Infrastructure change]
        direction LR
        I1[PR touching terraform/**] --> I2[plan, terraform test,<br/>Conftest, check-units] --> I3[review, merge] --> I4[apply workflow<br/>gated for prod]
    end
    subgraph GITOPS[Kubernetes change]
        direction LR
        G1[PR touching gitops/**] --> G2[helm template, kubeconform,<br/>kyverno test] --> G3[review, merge] --> G4[ArgoCD pulls<br/>no CI push]
    end
    subgraph APP[Application release]
        direction LR
        A1[new upstream tag] --> A2[import, Trivy scan, SBOM,<br/>keyless Cosign sign, push to ACR] --> A3[PR bumping digest<br/>in values-dev.yaml] --> A4[ArgoCD syncs<br/>dev auto, prod reviewed]
    end

    classDef tg fill:#efedff,stroke:#7c3aed
    classDef cd fill:#e1f5ee,stroke:#0f6e56
    classDef app fill:#f0efec,stroke:#57534e
    class I1,I2,I3,I4 tg
    class G1,G2,G3,G4 cd
    class A1,A2,A3,A4 app
```

| Change | Triggered by | PR checks | Deployed by | Rollback |
| --- | --- | --- | --- | --- |
| Infrastructure | Path filter `terraform/**`, `policy/**` | `hcl fmt`, `fmt`, `validate`, `tflint`, `checkov`, `terraform test`, plan, Conftest, `check-units.sh` | Apply workflow after merge; prod one stack per job, with approval | Revert PR, planned and applied like any change |
| Kubernetes | Path filter `gitops/**` | `helm template` per environment, `kubeconform`, `kyverno test` against the cluster policies | ArgoCD, on its next poll or a GitHub webhook | `git revert`; ArgoCD syncs back |
| Application release | A new upstream tag (Saleor publishes images; there is no application repository here) | The `release-images` workflow: Trivy, SBOM (Syft), keyless Cosign signature and provenance attestation | A bot PR changing only the image digest; dev merged automatically, prod promoted by a reviewed PR copying the same digest | Revert the digest bump |

- **GitHub Actions never runs `kubectl apply`.** For Kubernetes the merge is the deployment. CI holds no credentials for the workload clusters, so a compromised workflow cannot change them.
- **Signing is keyless, and signed once.** Cosign signs with the workflow's GitHub OIDC identity in the one-time `release-images` run that pushes to ghcr.io; Kyverno checks the issuer (`https://token.actions.githubusercontent.com`) and the workflow's subject. No signing key exists to store or lose. Per-session rehydration uses `cosign copy` from ghcr.io, so ACR never re-signs — the signature stays bound to the image digest ([ADR 0006](../adr/0006-acr-session-scoped-ghcr-upstream.md)).
- **ArgoCD reads the repository through a GitHub App or deploy key with read-only access.** A GitHub webhook to ArgoCD makes syncs near-instant instead of waiting for the poll interval.
- **Promotion is a Git change.** Promoting to prod copies an image digest that has already run in the environment before it, and Kyverno rejects any image not signed by the pipeline.

## Where each job runs

All AKS API servers, Key Vaults and PostgreSQL servers are private, so GitHub-hosted runners cannot reach their data planes. Only the stacks that create the hub runner run elsewhere:

| Runs on | Stacks and jobs |
| --- | --- |
| The engineer's machine | `_global/*` and `terraform/bootstrap` |
| GitHub-hosted runner | `hub/01-network`, `hub/02-shared` (they create the runner and its network); PR checks that need no Azure data plane |
| Hub runner | Every other apply and destroy; PR plans for stacks that touch a data plane or the Kubernetes API; smoke tests |

When no session is running, the hub runner does not exist. PR plans for stacks that need it are then marked "skipped: environment not running", and the apply workflow plans again before it applies.

- The runner is an Azure Container Apps job in the hub VNet, created by `hub/02-shared`, scaled from zero by the GitHub runner scaler, so it costs only while a job runs.
- **Runner image source — breaks the first-session chicken-and-egg.** The Container App pulls `ghcr.io/actions/actions-runner:<digest>` directly by digest on first creation. Container Apps is not subject to the AKS "images from ACR only" Azure Policy (that policy scopes to AKS clusters), so pulling from a public registry is allowed. This means `hub/02-shared` can create the runner in the same apply that creates ACR, without the runner needing to exist to populate ACR first. The `after_hook` on `02-shared` additionally mirrors the runner digest into ACR for air-gapped parity, but no resource depends on that mirror in Base Edition.
- Jobs select it with `runs-on: [self-hosted, hub]`.
- The repository is public, so the runner never runs workflows from forks: it serves only `main`, `workflow_dispatch` from `main`, and pull requests from branches of the repository itself, and workflows from outside contributors require approval.
- The runner's managed identity holds nothing except AcrPull. Each job signs in with the OIDC identity of the environment it works on, exactly as on a GitHub-hosted runner. Each environment identity holds Azure Kubernetes Service RBAC Writer on the management cluster's `argocd` namespace, so it can write its own cluster secret.

## Teardown order

Destroy runs the bootstrap order backwards. Terragrunt destroys dependents first, so `<env>/argocd-registration` goes before the cluster it registers:

1. `terragrunt destroy` on `<env>/argocd-registration` removes the cluster secret. The ApplicationSets delete that cluster's Applications, and their finalizers delete the Kubernetes objects.
2. An `after_hook` on that stack waits, for at most five minutes, until no Application labelled with the environment remains, so no Application is left stuck on a cluster that no longer exists.
3. The remaining stacks are destroyed in reverse dependency order. The gateway, disks and load balancers go with Terraform or with the cluster's node resource group, so no controller-made resource is left billing.

The wait lives in the stack, so `down.sh` still holds no ordering.

## Rules

- One owner per object: Terragrunt for the Azure API, ArgoCD for the Kubernetes API. The only Kubernetes objects Terragrunt creates are the ArgoCD install, the root Application and cluster secrets.
- Azure values reach Kubernetes only through cluster secret annotations, never copied by hand into `gitops/`. Add-ons are switched on per cluster only through cluster secret labels.
- CI never runs `kubectl apply`, `helm install` or `argocd app sync` against a workload cluster.
- Every Application uses automated sync with prune and self-heal, retries with backoff, and tolerates missing CRDs.
- Every image a cluster runs comes from ACR, pinned by digest.
- Only `hub/01-network` and `hub/02-shared` apply on GitHub-hosted runners; everything else in a session runs on the hub runner.
- Destroying an environment removes its registration first and waits for ArgoCD to finish cleaning up before the cluster goes.

**Interview answer:** "How do Terraform and GitOps work together without fighting?" They split by API. Terragrunt owns everything Azure Resource Manager manages and applies it once per merge; ArgoCD owns everything inside Kubernetes and reconciles it continuously from Git. Terraform touches Kubernetes only to bootstrap ArgoCD and to register each cluster, and the registration carries the Azure values the Helm charts need as annotations and the add-on switches as labels, so nothing is copied between the two by hand. Even the gateway is Terraform's, so the ingress controller never creates Azure resources that could outlive their cluster. CI never has workload cluster credentials: for Kubernetes, the merge is the deployment.

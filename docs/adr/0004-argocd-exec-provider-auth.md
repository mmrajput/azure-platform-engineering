# ADR 0004 — ArgoCD exec-provider auth to private AKS clusters

- **Status:** Accepted
- **Decided by:** engineer, 2026-12-04
- **Applies to:** L6 (platform services), [`08-deployment-workflow.md`](../architecture/08-deployment-workflow.md) (cluster-secret bridge), [`11-security.md`](../architecture/11-security.md) (ArgoCD workload identity)

## Decision

ArgoCD authenticates to every private AKS spoke with **Workload Identity federation via `argocd-k8s-auth azure`**, using the `workloadidentity` login method. One Azure managed identity per ArgoCD instance (on the management cluster), with a federated credential bound to the `argocd:argocd-application-controller` service account. Each spoke's cluster-secret carries the exec-provider stanza below verbatim.

No client secret, no certificate, no stored token. The management cluster already runs with `workload_identity_enabled = true` and `oidc_issuer_enabled = true` (both explicit in doc 04), so the plumbing exists.

## The exec-provider config, verbatim

```yaml
# In each spoke's cluster secret, data.config (JSON-encoded)
{
  "execProviderConfig": {
    "command":    "argocd-k8s-auth",
    "args":       ["azure"],
    "apiVersion": "client.authentication.k8s.io/v1beta1",
    "env": {
      "AAD_LOGIN_METHOD":          "workloadidentity",
      "AZURE_CLIENT_ID":           "<argocd-wi-client-id>",
      "AZURE_TENANT_ID":           "<tenant-id>",
      "AZURE_FEDERATED_TOKEN_FILE": "/var/run/secrets/azure/tokens/azure-identity-token",
      "AZURE_AUTHORITY_HOST":      "https://login.microsoftonline.com/"
    }
  },
  "tlsClientConfig": { "caData": "<cluster-ca-b64>" }
}
```

Terragrunt's `argocd-registration` stack renders this per spoke; the `AZURE_CLIENT_ID` comes from `env.hcl` (one workload identity per ArgoCD install), the CA from the `aks` module output, and the `AZURE_FEDERATED_TOKEN_FILE` path from the projected-service-account volume that AKS mounts when workload identity is enabled on the pod.

**ArgoCD version pin.** The exec-provider behaviour changed between ArgoCD 2.9 and 2.11 (env-var passthrough was fixed in 2.10). The platform pins ArgoCD to **v2.12.x** in `gitops/root/argocd.yaml`. A minor bump re-runs the smoke test below; a major bump needs a re-read of this ADR.

## Why not the alternatives

| Alternative | Why rejected |
| --- | --- |
| **AKS local accounts + bearer token in the cluster secret** | Doc 04 disables local accounts on every cluster; even if they were on, a long-lived token in a Kubernetes Secret is the exact posture the OIDC-everywhere rule in doc 11 forbids |
| **Service principal + client secret in Key Vault, read at startup** | Introduces a secret that would need rotation; defeats the Workload Identity story. The 2026-11 review called this out |
| **`kubelogin convert-kubeconfig` with `azurecli` mode** | Requires an interactive `az login`; cannot run inside a pod |
| **`kubelogin` with `msi` mode** | Uses the pod's IMDS identity, which is the AKS kubelet identity, not a per-workload identity. Cannot be scoped to ArgoCD only |
| **`kubelogin` with `workloadidentity` mode (same as `argocd-k8s-auth azure`)** | Functionally equivalent and does work, but the ArgoCD project ships `argocd-k8s-auth` on its init image and documents it as the supported path. Using it keeps the config inside what the ArgoCD release tests cover |

## Ordering: where the identity and credential are created

Terragrunt creates the Azure side; ArgoCD creates the Kubernetes side.

1. `_global/foundation` creates `mi-argocd` (user-assigned managed identity) — survives teardown, one per tenant.
2. `hub/03-mgmt-cluster` creates the federated credential on `mi-argocd` with subject `system:serviceaccount:argocd:argocd-application-controller` and the management cluster's OIDC issuer URL — session-scoped, destroyed and recreated with the cluster.
3. ArgoCD is installed with `serviceAccount.annotations["azure.workload.identity/client-id"] = "<mi-argocd-client-id>"` on the `argocd-application-controller` ServiceAccount, and the pod template carries `azure.workload.identity/use: "true"`. The projected token file lands at `/var/run/secrets/azure/tokens/azure-identity-token`.
4. For each spoke, `<env>/argocd-registration` grants `mi-argocd` the `Azure Kubernetes Service RBAC Cluster Admin` role on the spoke cluster resource — the role already documented in doc 11 as "scoped to the cluster resource, not the management group, intentional, and cannot currently be narrowed further".
5. The same stack writes the cluster secret with the exec-provider stanza above.

## Smoke test (phase 3, after `hub/03-mgmt-cluster` is up)

`scripts/smoke/argocd-exec.sh`:

```bash
# From the hub runner, with az login as the engineer:
kubectl -n argocd exec deploy/argocd-application-controller -- \
  argocd-k8s-auth azure 2>&1 | jq -e '.status.token' >/dev/null \
  && echo "exec-provider OK" \
  || { echo "exec-provider failed"; exit 1; }
```

The test fails if the federated token file is missing, the client ID is wrong, or the exec-provider cannot exchange the token. Run as the last step of phase 3; phase 3 is not released until it passes.

## Consequences

- **Code impact (phase 3, not this session):** `_global/foundation` adds `mi-argocd`. `hub/03-mgmt-cluster` creates the federated credential and installs ArgoCD with the workload-identity annotations. Each `<env>/argocd-registration` stack renders the exec-provider stanza into the cluster secret and grants the spoke role. `scripts/smoke/argocd-exec.sh` lands in the same phase.
- **Budget:** €0. User-assigned managed identities and federated credentials are free.
- **Lock-in:** the exec-provider stanza is the single source of truth for how ArgoCD authenticates to every private cluster. Changes need a new ADR.

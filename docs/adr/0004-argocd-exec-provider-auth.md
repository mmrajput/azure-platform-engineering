# ADR 0004 — ArgoCD exec-provider auth to private AKS clusters

- **Status:** Accepted
- **Decided by:** Mahmood Rajput, 2026-12-04
- **Applies to:** [`08-deployment-workflow.md`](../architecture/08-deployment-workflow.md) (cluster-secret bridge), [`11-security.md`](../architecture/11-security.md) (ArgoCD workload identity)

Revised 2026-12-07.
Revised 2026-12-08: wording shortened; decision unchanged.
Revised 2026-12-31: hub unit `03-mgmt-cluster` renamed `mgmt-cluster`; wording only, decision unchanged.

## Decision

ArgoCD authenticates to every private AKS spoke with `argocd-k8s-auth azure` in `workloadidentity` mode. One user-assigned managed identity (`mi-argocd`, in `_global/foundation`) with a federated credential bound to the `argocd:argocd-application-controller` ServiceAccount on the management cluster. Each spoke's cluster-secret carries this stanza:

```json
{
  "execProviderConfig": {
    "command":    "argocd-k8s-auth",
    "args":       ["azure"],
    "apiVersion": "client.authentication.k8s.io/v1beta1",
    "env": {
      "AAD_LOGIN_METHOD":           "workloadidentity",
      "AZURE_CLIENT_ID":            "<mi-argocd-client-id>",
      "AZURE_TENANT_ID":            "<tenant-id>",
      "AZURE_FEDERATED_TOKEN_FILE": "/var/run/secrets/azure/tokens/azure-identity-token",
      "AZURE_AUTHORITY_HOST":       "https://login.microsoftonline.com/"
    }
  },
  "tlsClientConfig": { "caData": "<cluster-ca-b64>" }
}
```

ArgoCD is pinned to **v2.12.x** in `gitops/root/argocd.yaml`; the exec-provider env-var passthrough was fixed in 2.10 and is stable in the pinned line. A minor bump re-runs the smoke test; a major bump re-reads this ADR.

Short summary: *"ArgoCD reaches every private spoke with its own workload identity, exchanged for an AKS bearer token by `argocd-k8s-auth`. No stored secret, no local account, no bearer token in a Kubernetes Secret."*

The four rejected alternatives — local accounts, service principal with a client secret in Key Vault, `kubelogin azurecli`, `kubelogin msi` — each break one of: no local accounts (doc 04), no long-lived secrets (doc 11), interactive-only, not scopable per workload.

## Consequences

- **Code impact (phase 3, not this session):** `_global/foundation` adds `mi-argocd`. `hub/mgmt-cluster` creates the federated credential (subject `system:serviceaccount:argocd:argocd-application-controller`, the management cluster's OIDC issuer URL) and installs ArgoCD with `azure.workload.identity/use: "true"` on the controller pod. Each `<env>/argocd-registration` grants `mi-argocd` the `Azure Kubernetes Service RBAC Cluster Admin` role on the spoke cluster resource (per doc 11) and renders the stanza above into the cluster secret. `scripts/smoke/argocd-exec.sh` runs at the end of phase 3 and fails the phase if the exec-provider cannot exchange a token.
- **Budget:** €0. Managed identities and federated credentials are free.

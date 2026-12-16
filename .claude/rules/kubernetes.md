---
glob: "gitops/**"
---

# Kubernetes / GitOps rules

- ArgoCD owns everything in `gitops/`. Never manage these objects from Terraform, except the ArgoCD bootstrap in `hub/03-mgmt-cluster` and the cluster secrets in `argocd-registration` stacks.
- Every workload container must set CPU and memory `requests` and `limits`.
- Every Deployment or StatefulSet with more than one replica needs a `PodDisruptionBudget`.
- Every namespace needs a `NetworkPolicy` that denies ingress by default.
- Containers must run as non-root. Set `runAsNonRoot: true` and a non-zero `runAsUser`.
- All images must come from ACR, referenced by digest (not tag) in production manifests.
- Azure values (Key Vault name, workload identity client IDs, gateway ID) are never hardcoded in YAML. They arrive as Helm values via ApplicationSet annotations on the ArgoCD cluster secret (GitOps Bridge pattern).
- Add-ons (cert-manager, Kyverno, ALB controller, Alloy, monitoring stack) are managed by ArgoCD from `gitops/addons/`. Never apply add-on changes with `kubectl apply`.
- ArgoCD upgrades itself from `gitops/root/argocd.yaml`. Never edit the ArgoCD Helm release in Terraform after the initial bootstrap.

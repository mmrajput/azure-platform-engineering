---
glob: "terraform/live/hub/**"
---

# Hub stack rules

- Stacks are numbered `01-network`, `02-shared`, `03-mgmt-cluster`, `04-observability`. The numbers encode the apply order; a new stack gets the next number and a dependency on the one before it.
- No single apply may run longer than 30 minutes. Split a stack if it would.
- Terragrunt owns everything in the hub behind the Azure API. ArgoCD owns everything behind the Kubernetes API. The only exceptions are the ArgoCD bootstrap in `03-mgmt-cluster` (Helm release + root Application + mgmt cluster secret) and the cluster secret in each `argocd-registration` stack. Never manage any other Kubernetes object from Terraform.
- `03-mgmt-cluster` applies ArgoCD once; later changes to the Helm release are made in `gitops/root/argocd.yaml`, not in Terraform.
- Azure values needed by Kubernetes objects (Key Vault name, workload identity client IDs, gateway ID) are written as annotations on the ArgoCD cluster secret by `argocd-registration` and read by ApplicationSets. Never copy Terraform outputs into YAML files.

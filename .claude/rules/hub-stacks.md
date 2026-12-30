---
glob: "terraform/live/hub/**"
---

# Hub stack rules

- Hub stacks are `network`, `shared-services`, `mgmt-cluster`, `alerts`, with no numeric prefixes. The apply order comes from `dependency` blocks, so a new stack declares a dependency on the stack before it. Every name in `env.hcl.stacks` must equal its folder name.
- No single apply may run longer than 30 minutes. Split a stack if it would.
- Terragrunt owns everything in the hub behind the Azure API. ArgoCD owns everything behind the Kubernetes API. The only exceptions are the ArgoCD bootstrap in `mgmt-cluster` (Helm release + root Application + mgmt cluster secret) and the cluster secret in each `argocd-registration` stack. Never manage any other Kubernetes object from Terraform.
- `mgmt-cluster` applies ArgoCD once; later changes to the Helm release are made in `gitops/root/argocd.yaml`, not in Terraform.
- Azure values needed by Kubernetes objects (Key Vault name, workload identity client IDs, gateway ID) are written as annotations on the ArgoCD cluster secret by `argocd-registration` and read by ApplicationSets. Never copy Terraform outputs into YAML files.

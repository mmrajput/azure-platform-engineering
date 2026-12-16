#!/usr/bin/env bash
# Tests for .claude/hooks/block-prod.sh
# Each test feeds a JSON hook payload to the script and checks the exit code.
# Exit 0 = allowed; exit 2 = blocked.
#
# Run from the repository root:
#   bash tests/hooks/test_block_prod.sh

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
HOOK="$ROOT/.claude/hooks/block-prod.sh"

pass=0
fail=0

run() {
  local description="$1"
  local command="$2"
  local expect="$3"   # "allow" or "block"

  local payload
  payload="$(printf '{"tool_input":{"command":"%s"}}' "$command")"

  local exit_code=0
  printf '%s' "$payload" | bash "$HOOK" >/dev/null 2>&1 || exit_code=$?

  local result
  if [[ "$expect" == "block" && "$exit_code" -eq 2 ]]; then
    result="PASS"
    ((pass++)) || true
  elif [[ "$expect" == "allow" && "$exit_code" -eq 0 ]]; then
    result="PASS"
    ((pass++)) || true
  else
    result="FAIL (exit=$exit_code, expected=$expect)"
    ((fail++)) || true
  fi

  printf "  %-6s %s\n" "$result" "$description"
}

echo "=== block-prod.sh: BLOCK cases ==="

# Terraform write ops
run "terraform apply"              "terraform apply -var-file=hub.tfvars"              block
run "terraform destroy"            "terraform destroy"                                  block
run "terraform import"             "terraform import azurerm_resource_group.rg /subs"  block
run "terraform state list"         "terraform state list"                               block
run "terraform state rm"           "terraform state rm azurerm_resource_group.rg"       block

# Terragrunt write ops
run "terragrunt run --all apply"   "terragrunt run --all apply"                         block
run "terragrunt run --all destroy" "terragrunt run --all destroy"                       block
run "terragrunt apply"             "terragrunt apply"                                   block

# kubectl write verbs
run "kubectl apply"                "kubectl apply -f gitops/apps/saleor.yaml"           block
run "kubectl delete"               "kubectl delete pod saleor-0"                        block
run "kubectl exec"                 "kubectl exec -it saleor-0 -- bash"                  block
run "kubectl edit"                 "kubectl edit deployment saleor"                     block

# az write verbs
run "az login"                     "az login"                                           block
run "az group create"              "az group create -n rg-test -l westeurope"           block
run "az group delete"              "az group delete -n rg-test"                         block
run "az aks update"                "az aks update -n aks-hub -g rg-hub-aks"             block

# Prod/global path references with non-read-only executables
run "terraform on prod path"       "terraform plan -chdir=terraform/live/prod/network"  block
run "terraform on _global path"    "terraform apply terraform/live/_global/foundation"  block

# Chained commands containing a write op
run "chained: plan && apply"       "terraform plan && terraform apply"                  block
run "chained: echo && destroy"     "echo hello && terraform destroy"                   block

echo ""
echo "=== block-prod.sh: ALLOW cases ==="

# Terraform read-only ops
run "terraform plan"               "terraform plan"                                     allow
run "terraform validate"           "terraform validate"                                 allow
run "terraform fmt"                "terraform fmt -recursive"                           allow
run "terraform test"               "terraform test -chdir=terraform/modules/network/tests" allow
run "terraform init -backend=false" "terraform init -backend=false"                    allow

# Terragrunt read-only ops
run "terragrunt run --all plan"    "terragrunt run --all plan"                          allow
run "terragrunt hcl validate"      "terragrunt hcl validate"                            allow
run "terragrunt hcl fmt"           "terragrunt hcl fmt --check"                         allow

# kubectl read ops
run "kubectl get pods"             "kubectl get pods -n saleor"                         allow
run "kubectl logs"                 "kubectl logs saleor-0"                              allow
run "kubectl describe pod"         "kubectl describe pod saleor-0"                      allow

# az read ops
run "az account show"              "az account show"                                    allow
run "az resource list"             "az resource list -g rg-hub-network"                 allow
run "az aks show"                  "az aks show -n aks-hub -g rg-hub-aks"               allow

# Read-only inspection of prod/global paths
run "git log on prod path"         "git log terraform/live/prod/network"                allow
run "cat on prod path"             "cat terraform/live/prod/env.hcl"                    allow
run "grep on _global path"         "grep subscription_id terraform/live/_global/foundation/terragrunt.hcl" allow
run "ls on prod path"              "ls terraform/live/prod/"                             allow

# Commit message containing the word "apply" must not be blocked
run "git commit mentioning apply"  "git commit -m docs: explain when to apply"          allow

# Empty command must not block
run "empty command"                ""                                                   allow

echo ""
if [[ "$fail" -eq 0 ]]; then
  printf "Result: %d passed, 0 failed\n" "$pass"
  exit 0
else
  printf "Result: %d passed, %d FAILED\n" "$pass" "$fail"
  exit 1
fi

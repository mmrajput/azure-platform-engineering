# Bootstrap Runbook

## BOOT-01: State storage account creation fails with `RequestDisallowedByAzure` (region not accepting new customers)

**Work item:** AB#31  
**Symptom:** The first `terraform apply` in `terraform/bootstrap` created the resource group, then failed on `azurerm_storage_account.tfstate`:

```text
RequestDisallowedByAzure: Resource 'sttfstatep6k1gb' was disallowed by Azure: The selected region
is currently not accepting new customers: https://aka.ms/locationineligible.
```

The apply stopped partway. Only `null_resource.encryption_at_host` and `rg-shared-tfstate` existed in the local state.  
**Root cause:** The sandbox is an Azure free trial subscription. Free trial subscriptions are restricted in busy regions, and `westeurope` was one of them. The block is applied when a resource is created. It does not show in SKU listings, so `az provider show` and SKU queries looked fine. The storage account name was not the cause.  
**Fix:** Decided in [ADR 0016](../adr/0016-sandbox-region-sweden-central.md): the sandbox uses `swedencentral`.

1. Prove a region is open by creating an empty storage account there and deleting it at once (the engineer runs these):

   ```bash
   T="sttest$(tr -dc 'a-z0-9' </dev/urandom | head -c 8)"
   az storage account create -n "$T" -g rg-shared-tfstate -l swedencentral \
     --sku Standard_LRS --kind StorageV2 --allow-shared-key-access false -o none \
     && echo "CREATE OK" || echo "CREATE FAILED"
   az storage account delete -n "$T" -g rg-shared-tfstate --yes
   ```

2. Change the `location` default in `terraform/bootstrap/variables.tf` (and the value in `tests/bootstrap.tftest.hcl`) from `westeurope` to `swedencentral`.
3. Delete the empty resource group, which cannot change region in place and has `prevent_destroy`:

   ```bash
   az group delete -n rg-shared-tfstate --yes
   ```

   `terraform state rm` was not needed. The next plan noticed the group was gone and planned to create it again.
4. Set the two variables in the shell, then plan and apply (9 to add, because `null_resource` already existed):

   ```bash
   export TF_VAR_engineer_object_id=$(az ad signed-in-user show --query id -o tsv)
   export TF_VAR_subscription_id=$(az account show --query id -o tsv)
   terraform plan -out=/tmp/bootstrap.tfplan
   terraform apply /tmp/bootstrap.tfplan
   ```

5. Restore `backend.tf`, then run `terraform init -migrate-state` and `terraform plan` (expected: `No changes`). Delete the local `terraform.tfstate*` files afterward.

**Notes:**
- `ARM_SUBSCRIPTION_ID` does not fill `var.subscription_id`; only `TF_VAR_subscription_id` does. The variable description now says so.
- Upgrading a free trial to pay-as-you-go keeps the remaining credit for the 30-day period, but removes the spending limit. See ADR 0016.

**Commits:** `305d1e5` (storage account renamed, the first name was taken globally), `53f2af2` (region and ADR 0016)  
**Reproduced on:** 2026-12-21, sandbox subscription (free trial), West Europe to Sweden Central

---

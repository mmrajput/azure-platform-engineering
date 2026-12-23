# ADR 0016 — Sandbox region: Sweden Central

- **Status:** Accepted
- **Decided by:** Mahmood Rajput, 2026-12-21
- **Applies to:** the Base Edition sandbox subscription. Every stack that sets `location`.
- **Requirement IDs:** NFR-06 (data residency), CON-02 (region constraint), CR-01 (DSGVO).
- **Relates to:** [ADR 0013](0013-primary-region.md). This ADR does not change ADR 0013's reasoning for customer deployments; it records that the sandbox cannot use West Europe.

Revised 2026-12-22: shortened to Decision and Consequences; decision unchanged.

## Decision

The sandbox uses **Sweden Central** (`swedencentral`) as its primary region. On 2026-12-21 the first apply of `terraform/bootstrap` (AB#31) failed in `westeurope` with `RequestDisallowedByAzure: ... The selected region is currently not accepting new customers`. The sandbox is an Azure free trial, and free trials are blocked in busy regions at the Resource Provider. That block does not show in SKU listings, so only a real create call proves a region is open.

Sweden Central was checked on 2026-12-21 against the sandbox subscription: the providers for AKS, Application Gateway for Containers, Azure Managed Redis, PostgreSQL Flexible Server, Container Apps, ACR and Network are offered; PostgreSQL has the Burstable, GeneralPurpose and MemoryOptimized editions; `Standard_D2s_v5` has no restrictions; and a test storage account was created and deleted. Sweden is inside the EU/EEA, so NFR-06 and CR-01 hold.

Rejected:

- Upgrading to pay-as-you-go and keeping `westeurope`. It is unverified whether the upgrade lifts the restriction, and it removes the free trial spending limit. The upgrade is a separate cost decision, due before the trial credit ends.
- Another EU region (`polandcentral`, `italynorth`, `francecentral`). Not tested, and the newer regions may lack services. No advantage over Sweden Central, which is already verified.

Not yet verified: the regional vCPU quota (`az vm list-usage -l swedencentral`) and the price difference to West Europe. Both must be checked before the first AKS apply and recorded in [14-cost-estimate.md](../architecture/14-cost-estimate.md).

## Consequences

- The `location` value moves from `westeurope` to `swedencentral` in `env.hcl` and in the bootstrap `location` default. Modules stay unchanged: they already take `location` as a variable (see ADR 0013 consequences).
- `rg-shared-tfstate` already exists in `westeurope` from the failed first apply. A resource group's region cannot change in place, and `prevent_destroy` blocks replacement. The engineer deletes the empty group and removes it from the local state, then re-plans. These steps are run by the engineer, not by Claude.
- Cost: the price difference to West Europe is unchecked and will come from the Azure retail prices API, with source and date, in `14-cost-estimate.md`.
- Budget control after an upgrade: needs budget alerts at fixed thresholds, because Azure no longer stops spending. Draft this as its own ADR when the upgrade is decided.
- ADR 0013 stays `Accepted` for customer deployments. Sweden Central is a sandbox choice, not a new customer default.

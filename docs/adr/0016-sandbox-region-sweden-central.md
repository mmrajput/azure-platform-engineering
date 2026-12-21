# ADR 0016 — Sandbox region: Sweden Central

- **Status:** Accepted
- **Decided by:** Mahmood Rajput, 2026-12-21
- **Applies to:** the Base Edition sandbox subscription. Every stack that sets `location`.
- **Requirement IDs:** NFR-06 (data residency), CON-02 (region constraint), CR-01 (DSGVO).
- **Relates to:** [ADR 0013](0013-primary-region.md). This ADR does not change ADR 0013's reasoning for customer deployments; it records that the sandbox cannot use West Europe.

## Context

[ADR 0013](0013-primary-region.md) fixes `westeurope` as the Base Edition primary region. On 2026-12-21 the first apply of `terraform/bootstrap` (AB#31) failed in `westeurope`:

```text
RequestDisallowedByAzure: ... The selected region is currently not accepting new customers
(https://aka.ms/locationineligible)
```

The sandbox subscription is an Azure free trial. Free trial subscriptions are restricted in busy regions, and the restriction blocks resource creation at the Resource Provider. It does not appear in `az storage account list-skus`-style SKU listings, so only a real create call proves a region is open.

Facts that bound the decision:

- The free trial credit expires 18 days after 2026-12-21. After that the subscription needs an upgrade to pay-as-you-go to keep running. An upgrade removes the free trial spending limit, so the €500 hard limit (standing rule 1) is no longer enforced by Azure; see Consequences.
- NFR-06 requires that data stays in the EU.
- Region access requests are, as far as the engineer found, not available to free trial subscriptions. Not independently verified.

## Options

### Option 1 — Sweden Central as sandbox primary

Verified on 2026-12-21 against the sandbox subscription:

| Check | Command (read-only unless noted) | Result |
| --- | --- | --- |
| AKS | `az provider show -n Microsoft.ContainerService` | offered |
| Application Gateway for Containers | `az provider show -n Microsoft.ServiceNetworking` | offered |
| Azure Managed Redis | `az provider show -n Microsoft.Cache` | offered |
| PostgreSQL Flexible Server | `az provider show -n Microsoft.DBforPostgreSQL` | offered |
| Container Apps environment | `az provider show -n Microsoft.App` | offered |
| ACR | `az provider show -n Microsoft.ContainerRegistry` | offered |
| Bastion, NAT Gateway | `az provider show -n Microsoft.Network` | offered |
| PostgreSQL editions | `az postgres flexible-server list-skus -l swedencentral` | Burstable, GeneralPurpose, MemoryOptimized |
| VM size `Standard_D2s_v5` | `az vm list-skus -l swedencentral --size Standard_D2s_v5` | no restrictions |
| Storage account creation | `az storage account create` (empty test account, deleted at once) | succeeded |

Not yet verified: the regional vCPU quota of the subscription (`az vm list-usage -l swedencentral`) and the price difference to West Europe. Both must be checked before the first AKS apply and recorded in [14-cost-estimate.md](../architecture/14-cost-estimate.md).

Data residency: Sweden, inside the EU/EEA, so NFR-06 and CR-01 hold. The DR pair named in ADR 0013 (North Europe) is not built in Base Edition, so no DR change is needed now.

### Option 2 — Upgrade to pay-as-you-go and keep `westeurope`

Matches ADR 0013 with no design change. Unverified whether the upgrade lifts the `westeurope` restriction. Removes the spending limit, so the €500 cap would rest on budget alerts only. The upgrade is needed after the trial in any case (see Context), so this option only decides the region, not whether to upgrade.

### Option 3 — Another open EU region (`polandcentral`, `italynorth`, `francecentral`)

Not tested. Newer regions (Poland, Italy) may lack some of the services in the table above. No advantage over Option 1, which is already verified.

## Recommendation

**Option 1.** It is the only EU region proven open for this subscription and it offers every Base Edition service. It needs no support request and no paid upgrade to start. Treat the pay-as-you-go upgrade as a separate cost decision, due before the trial credit ends.

## Consequences

- The `location` value moves from `westeurope` to `swedencentral` in `env.hcl` and in the bootstrap `location` default. Modules stay unchanged: they already take `location` as a variable (see ADR 0013 consequences).
- `rg-shared-tfstate` already exists in `westeurope` from the failed first apply. A resource group's region cannot change in place, and `prevent_destroy` blocks replacement. The engineer deletes the empty group and removes it from the local state, then re-plans. These steps are run by the engineer, not by Claude.
- On acceptance: update `CON-02` in `00-requirements.md`, the README ADR list and count, and the `westeurope` references in `docs/architecture/`. Not done in this draft.
- Cost: the price difference to West Europe is unchecked and will come from the Azure retail prices API, with source and date, in `14-cost-estimate.md`.
- Budget control after an upgrade: needs budget alerts at fixed thresholds, because Azure no longer stops spending. Draft this as its own ADR when the upgrade is decided.
- ADR 0013 stays `Accepted` for customer deployments. Sweden Central is a sandbox choice, not a new customer default.

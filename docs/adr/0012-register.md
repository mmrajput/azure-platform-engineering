# ADR 0012 — Creation-time decision register

Every architectural choice that is fixed at resource creation time, or whose change later is expensive. One row per decision. The register names what Base Edition picks today, what the Enterprise Edition path needs, how a later change propagates, and whether Base Edition already picks the Enterprise-compatible option.

**Every row is `unverified`.** A separate task checks each row against Microsoft Learn and updates the `verified` column to `verified: <date>` (or revises the row). Do not act on a row's "Change later" column before it is verified against the current Azure behaviour.

**Flags.** Rows where Base Edition does not pick the Enterprise-compatible option are marked 🚩 in the **Compatible?** column, with a "Fix" sub-bullet naming the smallest action. A 🚩 is not always a defect — some gaps are conscious (dev doesn't need zones) or cost-driven (prod on Burstable). The Fix line explains which.

## Networking and identity

| Decision | Base Edition choice | Enterprise Edition need | Change later | Compatible? | Verified |
| --- | --- | --- | --- | --- | --- |
| Hub/spoke CIDR plan and subnet reservations (incl. `AzureFirewallSubnet`, `GatewaySubnet`, `snet-resolver-inbound`, `snet-resolver-outbound`) | 10.x hub + per-env /16 spokes with all four reservations in place | Firewall, VPN, DNS Resolver attach to their named subnets | rebuild (VNet address space / subnet changes) | ✅ yes — reservations are in the plan today | unverified |
| AKS network plugin and dataplane | Azure CNI Overlay with Cilium (Managed) | Same | rebuild (dataplane change) | ✅ yes | unverified |
| AKS API access mode | Private cluster with authorised ranges via private endpoint | Same | rebuild | ✅ yes | unverified |
| AKS `outbound_type` | `userAssignedNATGateway` | `userDefinedRouting` via Azure Firewall | rebuild (AKS cannot flip `outbound_type` in place) | 🚩 no — flipping to UDR requires AKS rebuild. **Fix:** document in `enterprise-components.md` that adding Firewall is a scheduled AKS rebuild window; keep the Base Edition default. Confirm by spike 1 in ADR 0012 before committing to "rebuild" in docs. | unverified |
| AKS zones | `[1]` dev, `[1,2,3]` prod | `[1,2,3]` all envs | rebuild (node-pool recreate) | ✅ (prod); 🚩 (dev). **Fix:** none — dev intentionally skips zones for cost; documented as a conscious Base Edition choice. | unverified |
| AKS `sku_tier` | `Free` dev, `Standard` prod | `Standard` | in place | ✅ | unverified |
| Identity and RBAC scopes | One managed identity per env, scoped to that env's resource groups | Same, scoped to subscription | in place (scope widening) | ✅ | unverified |
| Naming convention | `<name>-<env>-<region>-<n>`, every resource carries `edition` tag | Same | in place | ✅ | unverified |

## PostgreSQL

| Decision | Base Edition choice | Enterprise Edition need | Change later | Compatible? | Verified |
| --- | --- | --- | --- | --- | --- |
| PostgreSQL Flexible Server networking mode | Private access (VNet integration, delegated subnet) | Same | rebuild (private vs public cannot be flipped) | ✅ yes | unverified |
| PostgreSQL SKU tier | `Burstable B1ms` dev, `Burstable B1ms` prod (Base Edition cost choice) | `General Purpose` with ZoneRedundant HA in prod | rebuild (tier change to GP is a new server; restore via `create_mode = "PointInTimeRestore"`) | 🚩 no — conscious Base Edition cost choice. **Fix:** document the migration as PITR to new GP server with scheduled downtime. Confirm by spike 2 in ADR 0012. | unverified |
| PostgreSQL zone-redundant HA | off | on | rebuild (HA is set at creation on supported SKUs only) | 🚩 no. **Fix:** same migration as above. | unverified |
| PostgreSQL retention | 7 days dev, 7 days prod (Base Edition) | 35 days in prod | in place (parameter change) | ✅ | unverified |
| PostgreSQL geo-redundant backup | off | on | rebuild (set at creation) | 🚩 no — costs money in Base Edition. **Fix:** document as rebuild; add a Base Edition module test that proves `geo_backup = true` plans successfully. | unverified |

## Storage, state, subscription layout

| Decision | Base Edition choice | Enterprise Edition need | Change later | Compatible? | Verified |
| --- | --- | --- | --- | --- | --- |
| Subscription layout | Single subscription; per-env resource groups; per-env `ARM_SUBSCRIPTION_ID_HUB`/`_DEV`/`_PROD` variables (same value today) | One subscription per environment under management groups | migration (values change + state copy per environment) | ✅ | unverified |
| Terraform state layout | One state account, one container per env (`tfstate-hub`, `tfstate-dev`, `tfstate-prod`); each container ACL scoped to that env's pipeline identity | One state account per env subscription (`_global` + hub in sub-hub's account); each env identity reads/writes only its own state | migration (container copy to new account + `env.hcl` values change) | ✅ | unverified |
| State account hardening | Versioning on, 30-day soft delete, Entra-only auth, private access, delete lock, enforced by policy | Same, replicated per subscription at bootstrap | in place (per-sub bootstrap under `terraform/bootstrap/<env>/`) | ✅ | unverified |
| Prod media blob redundancy | `LRS` (Base Edition default), `RA-GZRS` (Base Edition upgraded) | `RA-GZRS` + Regional DR origin | rebuild (redundancy change is set at creation for some tiers; verify) | ✅ (variable present) | unverified |
| Management-group hierarchy | Present; Base Edition subscription lives under it | Each env subscription lives under it | migration (subscription move between MGs) | ✅ | unverified |

## Policy and guards

| Decision | Base Edition choice | Enterprise Edition need | Change later | Compatible? | Verified |
| --- | --- | --- | --- | --- | --- |
| Tag model | `edition = base` on every resource; `env`, `owner`, `cost-center` | `edition = enterprise` on Enterprise Edition stacks only | in place (tag set at stack add) | ✅ | unverified |
| Budget guard (Azure Policy Deny on named expensive SKUs + €500 alert) | Assigned at Base Edition subscription scope | Removed; replaced by prod-grade `require-*` policies per subscription | in place (policy un-assign + reassign) | ✅ | unverified |
| Prod-grade `require-*` policies (zone-redundant SKUs, geo-redundant backup, 35-day retention, delete locks) | Assigned at prod resource group scope in Base Edition | Assigned at prod subscription scope | migration (reassign scope) | ✅ | unverified |

## Module seam variables (proven by Base Edition module tests)

| Decision | Base Edition choice | Enterprise Edition need | Change later | Compatible? | Verified |
| --- | --- | --- | --- | --- | --- |
| Network module `outbound_type` and `firewall_private_ip` | Variables present; `firewall_private_ip = null`; `outbound_type = "userAssignedNATGateway"` | Firewall stack sets `firewall_private_ip`; `outbound_type = "userDefinedRouting"` | in place (variable change) + AKS rebuild for `outbound_type` | ✅ (seam) | unverified |
| Network module `ddos_protection_plan_id` | Variable present; `null` default | DDoS stack sets it | in place (plan association) | ✅ (seam) | unverified |
| Edge module `origin_lock` (`X-Azure-FDID` ACL, `AzureFrontDoor.Backend` NSG) | Variable present; empty default | Front Door stack sets it | in place (ACL + NSG update) | ✅ (seam) | unverified |

## Supporting components

| Decision | Base Edition choice | Enterprise Edition need | Change later | Compatible? | Verified |
| --- | --- | --- | --- | --- | --- |
| Entra licence tier | Entra Free with security defaults (fallback path per `11-security.md`) | Entra P2 with PIM, Conditional Access | migration (tenant-level change; affects every subscription) | ✅ (fallback documented) | unverified |
| ACR tier | Premium, session-scoped (per ADR 0006), `ghcr.io` as persistent upstream | Premium, persistent, geo-replicated | in place (replication add) | ✅ | unverified |
| Key Vault placement | `_global/foundation` persistent, one per env, 90-day soft delete + purge protection (per ADR 0003) | Same, per environment subscription | in place (per-sub replication at bootstrap) | ✅ | unverified |

## Open items (verified by a separate task against Microsoft Learn)

- AKS `outbound_type` in-place support — the rebuild assumption is the biggest cost driver among the flagged rows. Confirm current Azure behaviour, or run spike 1 from ADR 0012.
- PostgreSQL Flexible Server tier upgrade semantics (Burstable → General Purpose). Confirm whether the migration is a tier change or a PITR to a new server. Spike 2 covers this.
- Storage account redundancy change (e.g. `LRS` → `RA-GZRS`) semantics — in-place, migration, or rebuild? Varies by tier; document per tier.
- Front Door Premium origin-lock interface on Application Gateway for Containers — confirm the ACL shape accepts `X-Azure-FDID`. Spike 3 covers this.

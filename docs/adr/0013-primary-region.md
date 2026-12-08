# ADR 0013 — Primary Azure region

- **Status:** Accepted
- **Decided by:** Mahmood Rajput, 2026-12-08
- **Applies to:** every stack — VNet CIDRs, DR pair, service availability, cost, compliance.
- **Requirement IDs:** NFR-06 (data residency), CON-02 (region constraint), CR-01 (DSGVO), CR-04 (BaFin).

## Context

The design currently uses West Europe (Netherlands) as the primary region and North Europe (Ireland) as the DR pair. This satisfies DSGVO Article 44–49 (data remains in the EEA) but places production data in the Netherlands, not in Germany. The primary customer profile is a regulated German enterprise (insurer, bank, health provider) under DORA/BaFin or KRITIS/NIS2. These firms sometimes require data to reside in Germany, not just in the EU.

Requirements doc NFR-06 notes the Germany-only variant and flags two constraints: PostgreSQL capacity is restricted for Pay-As-You-Go accounts in Germany West Central, and Germany North is a restricted region (access via Azure support request required). Section 10 (Gaps) records "Germany West Central as primary is an open decision, to be checked against service availability and cost before phase 1."

This ADR closes that gap. The decision must be made before phase 1 because VNet CIDRs, region-specific resource names, and the DR pair are fixed at stack creation time.

---

## Options

### Option 1 — West Europe primary + North Europe DR (current default)

**Primary:** `westeurope` (Netherlands)  
**DR pair:** `northeurope` (Ireland)

**Service availability (all Base Edition services confirmed):**

| Service | Available in West Europe | Available in North Europe |
| --- | --- | --- |
| AKS | ✅ | ✅ |
| PostgreSQL Flexible Server + zone-redundant HA | ✅ | ✅ |
| Application Gateway for Containers | ✅ | ✅ |
| Azure Container Registry Premium | ✅ | ✅ |
| Key Vault | ✅ | ✅ |
| Blob Storage (LRS / ZRS / RA-GZRS) | ✅ | ✅ |
| Container Apps Environment (hub runner) | ✅ | ✅ |
| Azure Monitor / Log Analytics | ✅ | ✅ |
| Azure Bastion Standard | ✅ | ✅ |
| NAT Gateway | ✅ | ✅ |
| Azure Managed Redis | ✅ | ✅ |

**Availability zones:** 3 zones in both regions.

**Cost (West Europe):** baseline; North Europe is comparable (<5% difference).

**Data residency:** Netherlands (primary) + Ireland (DR). Both in EU/EEA; satisfies DSGVO Art. 44–49. Data does not reside in Germany.

**Compliance fit:** adequate for ISO 27001, DSGVO and most NIS2 obligations. BaFin-regulated firms whose supervisory authority requires German data residency may object; this is a customer-specific requirement, not a universal rule.

**Risk:** no access restrictions, no quota concerns, all services available.

---

### Option 2 — Germany West Central primary + Germany North DR

**Primary:** `germanywestcentral` (Frankfurt)  
**DR pair:** `germanynorth` (Berlin)

**Service availability:**

| Service | Available in Germany West Central | Available in Germany North |
| --- | --- | --- |
| AKS | ✅ | ✅ (restricted region) |
| PostgreSQL Flexible Server + zone-redundant HA | ✅ (quota restricted for PAYG) | verify |
| Application Gateway for Containers | ✅ (confirmed 2026-12) | verify |
| Azure Container Registry Premium | ✅ | verify |
| Key Vault | ✅ | verify |
| Blob Storage (LRS / ZRS / RA-GZRS) | ✅ | ✅ |
| Container Apps Environment (hub runner) | ✅ | verify |
| Azure Monitor / Log Analytics | ✅ | verify |
| Azure Bastion Standard | ✅ | verify |
| NAT Gateway | ✅ | verify |
| Azure Managed Redis | verify | verify |

**Germany North — restricted region:** accessing Germany North requires raising an Azure support request to enable the subscription for a restricted region. This is a one-time operation but adds lead time. Services in Germany North are a subset of Germany West Central. All `verify` entries above should be confirmed before choosing this pair.

**Availability zones:** 3 zones in Germany West Central. Germany North: verify (may have fewer zones).

**Cost (Germany West Central):** approximately 5–15% higher than West Europe for most compute and storage SKUs (source: Azure pricing pages, December 2026).

**PostgreSQL quota restriction:** PostgreSQL Flexible Server General Purpose capacity in Germany West Central is restricted for Pay-As-You-Go accounts. A quota increase request to Azure support is required before the PostgreSQL module is applied. This adds a step to phase 1 preparation.

**Data residency:** both primary and DR data remain in Germany. This satisfies in-country residency requirements (German data protection authorities, some BaFin supervisory expectations, NIS2 BSI registration requirements).

**Compliance fit:** strongest fit for regulated German firms that require German data residency as a supervisory condition, not just a preference.

**Risk:** PostgreSQL quota restriction requires a support request before phase 4. Germany North requires a separate access request and service-availability check. Azure Managed Redis availability in Germany West Central is unconfirmed.

---

### Option 3 — Germany West Central primary + West Europe DR

**Primary:** `germanywestcentral` (Frankfurt)  
**DR pair:** `westeurope` (Netherlands)

This is a hybrid: production data in Germany, DR data in the Netherlands (still EU). It avoids the Germany North restricted-region problem while keeping the primary in Germany.

**Cost:** same 5–15% premium for primary; DR at West Europe baseline.

**Data residency:** primary in Germany; DR copy in Netherlands. DSGVO-compliant (EEA). Does not satisfy a German-residency requirement for the DR copy.

**Azure-recommended pair:** Microsoft's recommended DR pair for Germany West Central is Germany North. Using West Europe as DR means the pair is not an Azure-recommended geographic pair, which may increase the risk of a concurrent failure affecting both regions during a major Azure incident.

**Compliance fit:** adequate for DSGVO; not adequate for a supervisory requirement that all data, including backups, remain in Germany.

---

## Service availability summary (Base Edition)

| Service | West Europe | Germany West Central | Germany North |
| --- | --- | --- | --- |
| AKS | ✅ | ✅ | ✅ (restricted) |
| PostgreSQL Flexible Server | ✅ | ✅ (quota request) | verify |
| App Gateway for Containers | ✅ | ✅ | verify |
| Azure Managed Redis | ✅ | verify | verify |
| All other Base Edition services | ✅ | ✅ | verify |

---

## Recommendation

**Option 1 (West Europe + North Europe) for Base Edition.** No quota requests, no access restrictions, all services confirmed available, lowest cost. DSGVO-compliant (EU/EEA). The majority of German regulated firms accept Netherlands + Ireland for DSGVO purposes; in-country residency is a customer-specific requirement.

**Option 2 (Germany West Central + Germany North) or Option 3 (Germany West Central + West Europe) for regulated customers that require German data residency.** This is an Enterprise Edition customer-specific decision, not a Base Edition default. Document it as the first item to decide at customer onboarding for the regulated German profile.

**Before committing to Germany West Central as a customer's primary:**

1. File a PostgreSQL quota increase request for `Standard_D2ds_v5` and `Standard_D4ds_v5` in Germany West Central; allow 2–5 business days.
2. Verify Azure Managed Redis availability in Germany West Central.
3. If Option 2 (Germany North DR): file a restricted-region access request; verify service availability in Germany North for all Base Edition services.

**Base Edition implementation:** proceed with `westeurope` as the primary region and `northeurope` as the DR pair. No changes to `03-networking.md` or `env.hcl` examples.

**CON-02 update:** the requirements constraint `CON-02` is revised to: "West Europe + North Europe DR is the Base Edition default. Germany West Central is the documented variant for in-country residency; see ADR 0013 for the conditions and pre-steps."

---

## Alternatives rejected

**Germany West Central as Base Edition default.** Rejected. The PostgreSQL quota restriction and the Azure Managed Redis availability gap would block phase 1 without a support request; this is unnecessary overhead for a sandbox project. The compliance benefit (German data residency) only matters when a regulated customer requires it, which is a customer-onboarding decision, not a platform default.

**Germany North as a standalone primary.** Not considered. Germany North is a restricted region with limited service availability; it is only viable as a DR target, and only for Option 2.

## Consequences

- Base Edition builds in West Europe without any change to existing docs.
- The Germany West Central variant is documented here and in `00-requirements.md CON-02`; a customer choosing it must follow the pre-steps before phase 1.
- Register: no creation-time register rows are affected by this decision (all CIDR plans and subnet designs are region-agnostic; the same module runs in either region with a different `location` value).

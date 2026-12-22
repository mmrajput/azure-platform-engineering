# ADR 0013 — Primary Azure region

- **Status:** Accepted
- **Decided by:** Mahmood Rajput, 2026-12-08
- **Applies to:** every stack — VNet CIDRs, DR pair, service availability, cost, compliance.
- **Requirement IDs:** NFR-06 (data residency), CON-02 (region constraint), CR-01 (DSGVO), CR-04 (BaFin).

Revised 2026-12-08: wording shortened; decision unchanged.
Revised 2026-12-22: shortened to Decision and Consequences; decision unchanged.

## Decision

Base Edition uses **West Europe** as the primary region and **North Europe** as the DR pair. All Base Edition services are available there, no quota or access requests are needed, and the cost is lowest. Both regions are in the EEA, so DSGVO Articles 44–49 hold.

Germany West Central (with Germany North or West Europe as DR) is the documented variant for regulated customers who require data to stay in Germany. It is a customer-onboarding decision, not a Base Edition default. Before a customer commits to it:

1. Request PostgreSQL quota for `Standard_D2ds_v5` and `Standard_D4ds_v5` in Germany West Central (2–5 business days).
2. Verify Azure Managed Redis availability there.
3. If Germany North is the DR region, file the restricted-region access request and verify every Base Edition service in it.

Rejected: Germany West Central as the Base Edition default, because the PostgreSQL quota limit and the Redis gap would block phase 1 for no sandbox benefit. Germany North as a standalone primary was not considered, because it is a restricted region and only works as a DR target.

`CON-02` reads: "West Europe + North Europe DR is the Base Edition default. Germany West Central is the documented variant for in-country residency; see ADR 0013."

## Consequences

- Base Edition builds in West Europe without changes to existing docs. (The sandbox uses Sweden Central instead; see [ADR 0016](0016-sandbox-region-sweden-central.md).)
- A customer choosing Germany West Central follows the pre-steps above before phase 1.
- No creation-time register rows change. CIDR plans and subnet designs are region-agnostic; the same module runs in either region with a different `location` value.

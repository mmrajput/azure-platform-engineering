# Platform Requirements

**File:** docs/architecture/00-requirements.md  
**Date:** 2026-12-08  
**Status:** Draft — numbers marked `Assumption – confirm` await engineer sign-off; see Section 11.

> This document is the traceability yardstick. Every design decision, ADR, review finding, and test traces
> back to a requirement ID here. Requirements come from goals and context, not from the architecture — the
> architecture must satisfy them. Read this before drafting any ADR, reviewing any design decision, or
> planning Stage 2 work. Do not read `docs/review/` to derive requirements.

---

## 1. Purpose and scope

The platform is an application-agnostic Azure platform, built with production practices (policy-as-code,
GitOps, private networking, supply-chain security and tested backups) at sandbox scale, for teams shipping
containerised services. It provides governed infrastructure (AKS, Key Vault, PostgreSQL, ACR, Blob), a
GitOps delivery path (ArgoCD, GitHub Actions), and the security and observability a workload requires. It runs
any containerised application without change.

**Base Edition proves** the architecture, the workflows, and the repository structure end to end, on a
single engineer's budget of €500. It is a small but faithful slice of the full design — governance, a
private hub-and-spoke network, GitOps, a running workload, observability, supply-chain security and tested
backups.

**Enterprise Edition adds** high security (Azure Firewall, WAF, SIEM, CMK, mTLS) and high scalability
including availability (zone-redundant HA, DR, QA environment, one subscription per environment, managed
Redis, on-premises connectivity) when a customer requirement calls for them. Enterprise Edition components
are built per customer; none exist in this repository.

**Out of scope:** application source code; data-centre hardware; CI for application teams' own repositories;
workload-specific database schema; licensing of end-user devices.

---

## 2. Reference customer profiles

No real company is named. These are fictional composites drawn from market context.

**Primary — regulated German enterprise**  
A fictional German insurer, bank, or health provider. 2–5 million end customers (`Assumption – confirm`:
typical for a German online insurer or regional bank); regulated under DORA/BaFin or KRITIS/NIS2;
connected to its own on-premises data centre; 5–20 application teams on the platform (`Assumption –
confirm`: "several teams" per market context). Requires evidence-based compliance, hybrid connectivity,
and a documented exit strategy.

**Secondary — German commerce or travel platform**  
A fictional German online retailer or travel platform. Seasonal peaks of 5–10× normal traffic (market
context); availability-sensitive; ISO 27001 expected by B2B partners.

**Base Edition own profile**  
One engineer; €500 total project budget (14-cost-estimate.md); session-based environments; reference
workload is Saleor e-commerce (API + workers + PostgreSQL + Redis) plus a Next.js storefront.

---

## 3. Stakeholders and their concerns

| Stakeholder | Need from the platform | Key requirement IDs |
| --- | --- | --- |
| Application teams | Self-service onboarding, fast deploy path, clear contract, per-team dashboards | FR-01, FR-02, FR-07, NFR-08 |
| Platform team | Governed, testable, low-toil operations; one fact in one place | OR-01–OR-06, CON-01–CON-06 |
| CISO / ISO | Defence in depth, supply-chain integrity, incident audit trail, no standing admin | CR-01–CR-07, FR-04 |
| Compliance / DPO | EU data residency, DSGVO Article 30 records, data retention, breach notification | CR-01, NFR-06, NFR-07 |
| Auditors | Evidence per control, traceability to requirement, documented gaps | CR-01–CR-07, Section 10 |
| Operations / on-call | Runbooks, SLO burn-rate alerts, tested restores, low MTTR | FR-07, FR-08, NFR-09, OR-02 |
| FinOps / Finance | Visible cost per session, workload and environment; no bill surprises | FR-09, NFR-10, CON-03 |
| Management | Platform applies real engineering practices (IaC, GitOps, policy-as-code, observability) at sandbox scale; budget is controlled; project has a roadmap | NFR-01, CON-03 |
| End customers | Fast, available service; personal data handled lawfully | NFR-01, NFR-04, NFR-05, CR-01 |

---

## 4. Functional requirements

| ID | Requirement | Base Edition target | Enterprise Edition target | Source or assumption | Met by | Verified by |
| --- | --- | --- | --- | --- | --- | --- |
| FR-01 | A new application team can onboard and deploy without a platform-team ticket | Scaffold from template → push → ArgoCD sync to dev in under 30 min; no manual step | Same; QA environment also available | 21-developer-experience.md | 21-developer-experience.md, 10-workload-contract.md | Phase 4 smoke test |
| FR-02 | The platform provides a CI/CD path from push to signed image in dev and promotion to prod | Push → Trivy/Cosign/SBOM → ACR by digest → ArgoCD → dev; promotion = digest PR to prod | Same; promotion gated by change management record | 08-deployment-workflow.md, ADR 0006 | 08-deployment-workflow.md, ADR 0006 | Phase 4 release-images workflow; phase 5 promotion |
| FR-03 | The platform provides isolated dev and prod environments; a team can promote between them | Dev + prod; each is a resource-group set in one subscription; promotion path between them | Dev + prod + QA; one subscription per environment | 06-deployment-control.md, ADR 0001 | 06-deployment-control.md, ADR 0001 | Pre-commit `check-units.sh`; CI edition-tag Conftest rule |
| FR-04 | Secrets are stored in Key Vault and reach workloads without credentials in Git or images | Key Vault in persistent layer; Secrets Store CSI mounts secrets at pod start; no credentials in Helm values | Same; customer-managed keys and encryption at host added in Enterprise Edition | 11-security.md, ADR 0003, ADR 0005 | ADR 0003, ADR 0005 | Phase 3: seed-vault.sh; phase 4: CSI mount verified by smoke test |
| FR-05 | The platform provides PostgreSQL and Redis for application workloads | PostgreSQL Flexible Server (private endpoint, Entra auth); in-cluster Redis via ArgoCD | Azure Managed Redis (Balanced B10 min, non-clustered for Celery); PostgreSQL zone-redundant HA | 10-workload-contract.md, 01-overview.md | 10-workload-contract.md | Phase 4: Saleor smoke test including DB and queue |
| FR-06 | The platform terminates TLS, provisions DNS records, and routes public HTTP traffic | Application Gateway for Containers; cert-manager issues TLS; private DNS zones in hub | Front Door Premium + WAF + origin lock in front of AGC | 03-networking.md, 01-overview.md | 03-networking.md, 01-overview.md | Phase 4 smoke test: HTTPS + cert verified |
| FR-07 | Each team has dashboards, SLO alerts, and log/trace access for its workloads | Grafana on mgmt cluster; Prometheus + Loki + Tempo; SLO via Sloth; per-namespace isolation | Azure Managed Grafana for cross-session persistence; one view of Azure + Kubernetes | 12-observability.md, ADR 0009 | 12-observability.md, ADR 0009 | Phase 6: SLO burn-rate alert fires on injected error |
| FR-08 | The platform protects data against accidental deletion, bad migrations, and failures, with timed restore targets | PITR 7 days dev / 35 days prod (13-storage-backup-dr.md); Blob versioning + soft delete; Azure Backup for AKS; tested in restore test session | Zone-redundant HA (RPO 0 on zone failure); geo-restore; regional DR; on-prem copy | 13-storage-backup-dr.md | 13-storage-backup-dr.md | Phase 6 restore test session; results in docs/dr/results.md |
| FR-09 | Cost per session, workload, and environment is visible before and after every change | Infracost diff on every PR; OpenCost in cluster; `env`/`edition`/`cost-center` tags; per-env budget alerts; session cost in docs/cost/sessions.md | Reservations and savings plans for long-running environments | 14-cost-estimate.md | 14-cost-estimate.md | Phase 1: budget alert fires; phase 4: OpenCost metrics in Grafana |
| FR-10 | The platform runs a complete e-commerce application (storefront + API + workers) as the reference workload, proving application-agnosticism | Next.js storefront for Saleor on AKS, built and signed by the platform CI; cacheable catalogue pages; live cart and checkout | Same at Enterprise Edition scale and HA settings | Task brief; 10-workload-contract.md | ADR pending (storefront) | Phase 4: storefront loads catalogue, adds to cart, reaches checkout |

---

## 5. Non-functional requirements

| ID | Requirement | Base Edition target | Enterprise Edition target | Source or assumption | Met by | Verified by |
| --- | --- | --- | --- | --- | --- | --- |
| NFR-01 | Availability SLO | No formal SLO; designed for ≥99.9% while running `Assumption – confirm`: session-based, no traffic data | 99.95% `Assumption – confirm`: typical for a German regulated platform | `Assumption – confirm` | gap | Enterprise Edition: Sloth SLO with 30-day error budget |
| NFR-02 | RTO per data tier | Tier 0 (state) <2 hr; Tier 1 DB <1 hr PITR; Tier 2 (platform) ~10 min (`up.sh`); Tier 3: not recovered (13-storage-backup-dr.md) | Zone failure Tier 1: ~2 min (zone-redundant HA); region failure Tier 1: 4 hr design target (13-storage-backup-dr.md, not drilled) | 13-storage-backup-dr.md | 13-storage-backup-dr.md | Phase 1 (state); phase 4 (PITR); phase 6 restore test session; docs/dr/results.md |
| NFR-03 | RPO per data tier | Tier 1 DB: <5 min (PITR); Tier 1 media: <15 min (RA-GZRS secondary); Tier 2: 0 (Git) (13-storage-backup-dr.md) | Zone failure: RPO 0 (HA); region DB: <1 hr (geo-restore); media: ~15 min (RA-GZRS) | 13-storage-backup-dr.md | 13-storage-backup-dr.md | Phase 6 restore test session |
| NFR-04 | Normal and peak load | 50 req/s `Assumption – confirm`: single-team reference workload | 500 req/s catalogue (cacheable) / 50 req/s cart+checkout (live) normal; 5–10× peak `Assumption – confirm`: typical German online insurer; peak factor from market context | Market context (peak factor); `Assumption – confirm` (baseline) | gap | Phase 6 k6 load test; docs/slo/ |
| NFR-05 | Latency | p99 <2 s page load, <500 ms API response `Assumption – confirm`: typical e-commerce/insurance SLA | Same | `Assumption – confirm` | gap | Phase 6 k6 load test |
| NFR-06 | Data residency | EU: West Europe (primary) + North Europe (DR); data never leaves the EU (13-storage-backup-dr.md) | Same; Germany-only variant: Germany West Central + Germany North (access request required, 13-storage-backup-dr.md) | 13-storage-backup-dr.md | 13-storage-backup-dr.md | Azure region label on every resource |
| NFR-07 | Data retention | Audit logs: 13 months (when requirement adopted, 13-storage-backup-dr.md); PostgreSQL dev: 7 days; prod: 35 days when setting adopted (13-storage-backup-dr.md) | Same; vaulted long-term PostgreSQL backups: 12 months | 13-storage-backup-dr.md | 13-storage-backup-dr.md, Azure Policy | Phase 2: Conftest backup rules; Azure Policy audit at prod scope |
| NFR-08 | Deployment frequency and change lead time | On-demand; ArgoCD sync to dev ≤3 min after merge (21-developer-experience.md) | Multiple times per day; prod gated by change record `Assumption – confirm`: regulated change cadence | 21-developer-experience.md (3 min sync); `Assumption – confirm` (cadence) | 08-deployment-workflow.md, 06-deployment-control.md | Phase 4: ArgoCD sync measured; phase 5: prod promotion |
| NFR-09 | MTTR | 4 hr `Assumption – confirm`: one engineer, business hours | 1 hr `Assumption – confirm`: typical regulated platform expectation | `Assumption – confirm` | gap; partially docs/runbooks/ (phase 6) | Phase 6 game-day |
| NFR-10 | Cost per environment per month | ~€13/session on demand; persistent layer €3–8/month (14-cost-estimate.md) | Enterprise Edition prod: €3,000–8,000/month `Assumption – confirm`: derived from EE add-on costs, exact mix unknown | 14-cost-estimate.md (Base Edition); `Assumption – confirm` (Enterprise Edition) | 14-cost-estimate.md | Actual cost in docs/cost/sessions.md |

---

## 6. Compliance requirements

Status verified 2026-12-08. No certification is claimed; this table answers the auditor's first question.

| ID | Regulation | In force / status | Key platform control | Evidence | Base / Enterprise Edition |
| --- | --- | --- | --- | --- | --- |
| CR-01 | DSGVO (EU 2016/679) | In force since 25 May 2018 | Art. 5/25: private endpoints, Workload Identity, no stored credentials; Art. 30: Activity Log in persistent Log Analytics; Art. 32: PITR + timed restores; Art. 33: security alerts → runbook; Art. 44–49: West Europe + North Europe = EU | docs/dr/results.md; Log Analytics retention; 11-security.md | Base (controls built); Enterprise (CMK and Sentinel deepen Art. 32 and 33) |
| CR-02 | ISO 27001:2022 | Current edition published Oct 2022 | A.5.15: Entra ID + PIM + Azure RBAC; A.5.30: restore test session; A.8.9: Git + Azure Policy; A.8.24: TLS 1.2, platform-managed keys; A.8.28: Trivy + Cosign + SLSA | Defender for Cloud regulatory-compliance dashboard; docs/dr/results.md; Conftest tests | Base (design evidence); Enterprise (CMK fully closes A.8.24; Sentinel closes A.5.25) |
| CR-03 | DORA (EU 2022/2554) | Applicable from 17 Jan 2025; entered into force 16 Jan 2023; replaces BAIT/VAIT/KAIT (abrogated 17 Jan 2025); BAIT phased out 31 Dec 2026 | ICT risk management: Azure Policy + Kyverno + supply chain; incident reporting: security alert runbook; resilience testing: phase 6 load test + restore test session; third-party ICT risk: ACR by digest + Trivy; exit strategy: FR-13 | docs/runbooks/; docs/dr/results.md; docs/slo/; Defender CSPM | Base (design evidence for regulated customers); Enterprise (Sentinel, CMK, on-prem copy meet full ICT risk and exit requirements) |
| CR-04 | BaFin supervisory expectations (BAIT/VAIT) | BAIT (Circular 10/2017, Dec 2024 update) phased out 31 Dec 2026; DORA primary from 17 Jan 2025; BaFin simplified ICT guidance Aug 2025 | See DORA (CR-03); BaFin-specific: private AKS API + Bastion (no public admin); Entra ID P2 + PIM (privileged access); Key Vault persistent with purge protection (key management) | BaFin supervisory guidance Jul 2024, Aug 2025; 11-security.md | Base (design evidence only; no BaFin engagement in Base Edition); Enterprise (full ICT risk framework, CMK, Sentinel) |
| CR-05 | NIS2 / KRITIS (Germany) | NIS2UmsuCG in force 6 Dec 2025 (Directive 2022/2555; ~29,500 orgs in Germany regulated as "important" or "particularly important"); KRITIS-Dachgesetz: `verify: exact enactment date` | Registration with BSI; incident reporting: security alert workflow + runbook; risk management: Azure Policy + Kyverno + supply chain; network segmentation: hub-and-spoke + private endpoints + NSGs | BSI press release 2025-12-05; docs/runbooks/; policy/ | Base (design evidence only; no BSI registration); Enterprise (formal registration, Sentinel, Azure Firewall) |
| CR-06 | BSI C5:2020 | Azure holds C5 Type 2 attestation (combined with SOC 2 Type 2 report, latest March 2025); C5 catalogue revised 2025/26 | Azure-managed controls inherited from attestation; platform: private endpoints, Entra-only auth, AKS private API, Key Vault purge protection, diagnostic settings on all resources | Azure C5 attestation report (Service Trust Portal); 11-security.md | Base (Azure-side controls inherited; platform-layer controls designed); Enterprise (CMK, Sentinel close remaining gaps) |
| CR-07 | BSI IT-Grundschutz | Edition 2023 (last published edition; BSI transitioning to digital IT-Grundschutz++ format, 921 requirements in 19 practices) | ISMS.1: ADR discipline + standing rules; OPS.1.1.3: AKS auto-upgrade + Renovate; OPS.1.1.5: diagnostic settings + Log Analytics; DER.2: PITR + Blob versioning + restore test; mapping in 11-security.md | 11-security.md BSI IT-Grundschutz mapping table; docs/adr/ | Base (informational mapping, no certification claim); Enterprise (CMK and Sentinel close additional controls) |

---

## 7. Hybrid connectivity and portability

The primary customer profile requires private connectivity to its own data centre, identity continuity with
on-premises Active Directory, and a documented exit path that works without Azure. These are requirements
of the platform, not optional features. Seams for all three exist in Base Edition; full implementation is
Enterprise Edition.

| ID | Requirement | Base Edition target | Enterprise Edition target | Source or assumption | Met by | Verified by |
| --- | --- | --- | --- | --- | --- | --- |
| FR-11 | Private connectivity to on-prem data centre | GatewaySubnet + AzureFirewallSubnet reserved in every hub VNet at no cost (seam exists) | VPN Gateway (active-active, VpnGw1); DNS Private Resolver; on-prem machines resolve private endpoint FQDNs | 03-networking.md; enterprise-components.md | 03-networking.md (seams); enterprise-components.md (component) | Base: seam test `modules/network`; Enterprise: first customer build |
| FR-12 | On-prem identity federation with the platform's Entra ID tenant | Entra ID is the authority; no federation in Base Edition | Entra ID Connect Sync or SAML/OIDC federation; Conditional Access scoped to federated users `Assumption – confirm`: typical for a regulated German enterprise | `Assumption – confirm` | gap | Customer ADR at first onboarding |
| FR-13 | Exit strategy: workload can restart outside Azure from an on-prem copy | Clusters rebuild from Git; IaC in GitHub; Terraform state RA-GZRS readable in secondary region (13-storage-backup-dr.md) | Nightly pg_dump + media + Git mirror + signed images to on-prem object storage; restore into on-prem PostgreSQL proven; on-prem workload started against restored data | 13-storage-backup-dr.md | 13-storage-backup-dr.md (design); enterprise-components.md (on-prem copy component) | Enterprise: on-prem restore test |

---

## 8. Operating model

| ID | Requirement | Base Edition target | Enterprise Edition target | Source or assumption | Met by | Verified by |
| --- | --- | --- | --- | --- | --- | --- |
| OR-01 | Support hours | Business hours Mon–Fri 09:00–17:00 CET `Assumption – confirm`: single-engineer project | 24/7 on-call with defined escalation path `Assumption – confirm` | `Assumption – confirm` | gap | First customer SLA at onboarding |
| OR-02 | Incident management | Security alert runbook (docs/runbooks/); MTTR from NFR-09; postmortem after each game-day | PagerDuty or equivalent; customer SLA | 11-security.md (runbook planned phase 6) | docs/runbooks/ (phase 6) | Phase 6 game-day |
| OR-03 | Change management | ADR for every architecture decision; PR review on main for all code; prod apply gated by GitHub environment | Formal change record for regulated customers; RFC for breaking changes; freeze windows | 09-delivery-workflow.md; ADR 0002 | 09-delivery-workflow.md; docs/adr/ | Phase 2: PR gates enforced |
| OR-04 | AKS upgrade cadence | Auto-upgrade channel for node patches; minor version: quarterly `Assumption – confirm`: specific cadence not stated in existing docs | Same; change window required for regulated environments | 11-security.md (auto-upgrade channel); `Assumption – confirm` (quarterly) | 11-security.md | Phase 3: auto-upgrade channel configured |
| OR-05 | Maintenance windows | Not formalised `Assumption – confirm`: Sunday 02:00–06:00 CET typical for German regulated customers | Maintenance window defined in customer SLA | `Assumption – confirm` | gap | First customer SLA |
| OR-06 | Documentation language | English (all technical documentation in this repository) | English; German-language compliance summary available on request `Assumption – confirm` | `Assumption – confirm` | gap | First customer handover |

---

## 9. Constraints

| ID | Constraint | Detail | Source |
| --- | --- | --- | --- |
| CON-01 | Azure-only | AKS, Key Vault, PostgreSQL Flexible Server, ACR, Blob; no multi-cloud infrastructure in Base Edition | CLAUDE.md |
| CON-02 | Region: West Europe primary | West Europe + North Europe DR recommended; Germany West Central variant documented for in-country data requirement | 13-storage-backup-dr.md |
| CON-03 | €500 hard budget | Azure budget alert at €450; Azure Policy denies named expensive SKUs; no Enterprise Edition component is ever created in this project | 14-cost-estimate.md; ADR 0001 §8 |
| CON-04 | One engineer | All design, build, review and operations by one engineer; decisions are the engineer's (ADR discipline) | CLAUDE.md |
| CON-05 | Session-based environments | Base Edition environments are created at session start and destroyed at session end; a small persistent layer survives | 06-deployment-control.md; 14-cost-estimate.md |
| CON-06 | No real customer yet | Base Edition is a reference implementation; no customer data, no customer SLA, no customer regulatory obligation | ADR 0001 |

---

## 10. Gaps

Requirements whose "met by" column is "gap". Stage 2 addresses these; no fixes here.

- **FR-12** On-prem identity federation: not built in any edition; customer ADR required at first onboarding.
- **NFR-01** Platform availability SLO: no formal SLO target document for the platform itself; workload-level SLOs only (docs/slo/).
- **NFR-04** Load targets: no load specification document; assumptions A-03–A-05 must be confirmed and a k6 load test baseline established (phase 6).
- **NFR-05** Latency targets: no latency target document; assumption A-06 must be confirmed and measured in the phase 6 k6 load test.
- **NFR-09** MTTR: no MTTR target in existing docs; docs/runbooks/ planned for phase 6; assumptions A-07/A-08 must be confirmed.
- **OR-01** Support hours: not formalised; assumption A-12 must be confirmed and recorded in a customer SLA at first onboarding.
- **OR-05** Maintenance windows: not formalised; assumption A-15 must be confirmed at first customer onboarding.
- **OR-06** Documentation language: English only today; German-language compliance summary not yet produced.

---

## 11. Assumptions to confirm

Every value marked `Assumption – confirm` in sections 2–9. Confirm or change each before treating the
requirement as decided.

| ID | Value | Reason | My decision |
| --- | --- | --- | --- |
| A-01 | Enterprise Edition availability SLO: 99.95% | Typical for a German regulated platform (bank, insurer, health provider) | |
| A-02 | Base Edition designed availability: ≥99.9% while running | Session-based; no published platform SLO; design targets this but it is not measured | |
| A-03 | Normal load Base Edition: 50 req/s | Single-team reference workload; no traffic data | |
| A-04 | Normal load Enterprise Edition: 500 req/s catalogue (cacheable); 50 req/s cart+checkout (live) | Typical for a German online insurer or bank portal | |
| A-05 | Peak load Enterprise Edition: 2,500–5,000 req/s catalogue; 250–500 req/s cart+checkout | 5–10× of A-04; commerce/travel profile per market context | |
| A-06 | p99 latency: <2 s page load, <500 ms API response | Typical e-commerce and insurance portal SLA | |
| A-07 | MTTR Base Edition: 4 hours | One engineer; business hours only | |
| A-08 | MTTR Enterprise Edition: 1 hour | Typical regulated platform expectation | |
| A-09 | Deployment frequency Enterprise Edition: multiple times per day | Modern platform cadence; regulated change management may add a gate | |
| A-10 | Change lead time Enterprise Edition: <2 hours merge to production | Regulated customers often add a change-approval step | |
| A-11 | Enterprise Edition prod cost: €3,000–8,000/month | Derived from EE add-on costs in 14-cost-estimate.md; exact component mix unknown without customer spec | |
| A-12 | Support hours Base Edition: Mon–Fri 09:00–17:00 CET | Single-engineer project | |
| A-13 | On-call acknowledge (Enterprise Edition): <30 min; contain: <1 hr | Typical for a regulated platform | |
| A-14 | AKS minor version upgrade cadence: quarterly | Auto-upgrade channel in 11-security.md; specific cadence not stated | |
| A-15 | Maintenance window: Sunday 02:00–06:00 CET | Typical for German regulated customers | |
| A-16 | Documentation: English (technical); German summary on request | Single engineer; international tooling; German regulated customers often require German | |
| A-17 | Primary customer application teams: 5–20 | "Several teams" per market context | |
| A-18 | Primary customer end customers: 2–5 million | "Few million" per market context | |

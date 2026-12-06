# 2026-12 Independent Senior Azure SA Review

**Reviewer:** Senior Azure Solution Architect, outside the design team.
**Date:** 2026-12-05.
**Branch:** `docs/review-azure-sa-2026-12`.
**Scope:** design-only repository. Phases 5–6 are design per ADR 0010; phase 4 is the last live build.
**Method:** blind pass through `docs/architecture/` and `docs/adr/` first; reconciled with existing `docs/review/*` last.

---

## 1. Executive summary

- **Demo goal — prove the design works.** **Pass with caveats.** The module-stack-profile layout is coherent, the four guards are real, the policy/Conftest/Azure Policy triplet is proper defence in depth, and ADR 0010's "run dev end to end, record one prod cutover" is an honest trade with the €500 budget. The caveat is that several *workflows* (dev → prod digest promotion, timed region restore, backup-with-timed-restore, alert-to-runbook game-day) are "on paper, run once, recorded" rather than "proven in CI", and ADR 0010 is explicit about that. For a portfolio they are enough; for a customer gate they are not.
- **Enterprise goal — high security and high scalability (millions of users).** **Fail for scenario C; marginal for B; pass for A with listed changes.** The security *shape* is strong (PIM, OIDC-scoped CI, images-by-digest-with-signature, default-deny NetworkPolicy, admission). The scalability *shape* is a single-region, single-writer PostgreSQL design behind one global edge — appropriate for 100k DAU, under-sized for 1M DAU without read-side changes, and the wrong shape for a 10M-DAU flash-sale. The design never claims otherwise, but it also does not state a capacity target, which is Priority 2's first gap.
- **Path without redesign.** **Yes, with three one-way doors that need to close before phase 1.** The seam catalogue in ADR 0001 and the operational procedure in `enterprise-rollout.md` are good. The gaps are (a) the `profile` is hardcoded in `root.hcl` so one environment cannot be Enterprise while others stay Demo, (b) `subscription_id` is read from a single `ARM_SUBSCRIPTION_ID` env var in every `env.hcl`, and (c) `bootstrap.md` only creates one state account but `enterprise-rollout.md` assumes a `terraform/bootstrap/<env>/` per subscription that is not in the tree. All three are small code changes; all three are cheaper to make before phase 1 than after.

**Scalability scenarios (verdict per scenario, rests on the design alone per ADR 0010):**

- **A — 1M registered, ~100k DAU:** Yes, with listed changes (bump PostgreSQL SKU to GP D4+ with PgBouncer, add Redis cache for GraphQL, add a search index, state a storefront ADR).
- **B — 1M DAU:** Yes with more listed changes (PostgreSQL D8+ with a read replica path — needing application work — or a caching layer that absorbs most reads; AGC capacity planning; NAT Gateway outbound IPs).
- **C — 10M DAU with 10× flash-sale peaks:** No, needs redesign (multi-region active-passive is not enough; checkout write ceiling on a single PostgreSQL writer; no external search engine; no event bus; concentration in one region).

---

## 2. Demo → Enterprise

**Verdict: Extends with listed Demo changes.** Three small changes to make *before phase 1* close the three remaining one-way doors. The seam catalogue is complete for every stack that has a seam; it is incomplete for a handful of Enterprise rows that have no seam at all (see audit below).

### 2.1 Rollout dry-run (walking `enterprise-rollout.md` against the end-of-phase-4 Demo)

| Step | What Terraform/Terragrunt would do | Why | Class |
| --- | --- | --- | --- |
| 1. Unassign guard 4 | Remove one Azure Policy assignment at the subscription scope | Required so every `profile = enterprise` resource may be created | **Extension** |
| 2. Add `enterprise.hcl` | New file in `_profiles/`; no stack change | Profile selector picks it up | **Extension** |
| 3. Flip `profile = "demo"` → `profile = "enterprise"` in `root.hcl` | One-line change | Every stack re-plans against Enterprise values and tags everything `profile = enterprise` | **Extension** — BUT see SA-01: today this flip is *global*, so one environment cannot stay Demo while others are Enterprise. Fails the "mixed-profile customer rollout" case. |
| 4. Per-component plug-ins | New stacks: `hub/firewall`, `hub/vpn`, `hub/dns-resolver`, `hub/ddos`, `prod/frontdoor`, `prod/redis`, `hub-dr/*`, `prod-dr/*`, `data/*` | Each new stack is created from its module | **Extension** (or **fail** for stacks whose modules are not written — the ADR 0001 claim depends on every Enterprise module being present with tests; today they are not, see SA-05). |
| 5. Apply | `run --all apply` under the gated workflow | New resources created | **Extension**, assuming step 4 is clean |
| 6. Rebuild creation-time-fixed resources | Destroy and re-apply AKS (for `outboundType` + `zones`), destroy and re-apply PostgreSQL (for `zone-redundant HA`, `geo-redundant backup`) | AKS `outboundType` and `zones[]` are fixed at creation; PostgreSQL HA mode and geo-backup are fixed at creation | **Rebuild** — see SA-02: the *data path* is where this hurts. The Demo's prod PostgreSQL is Burstable with geo-backup *off*. "Rebuild from code, restore from backup" requires a geo-backup to restore from — which the Demo does not have. The real Enterprise rollout needs a `pg_dump` / logical replication cutover plan, not a trivial `create_mode = GeoRestore`. |
| State move | Not addressed | Subscription per environment implies each env's state belongs in its own subscription's state account (per `bootstrap.md`'s own re-bootstrap narrative) | **Redesign** unless SA-03 closes it in the Demo |

No step is classed **redesign** *provided* SA-01, SA-02 and SA-03 are addressed in the Demo. If they are not, step 3 is a redesign (profile granularity), step 6 is a redesign (no geo-restore source), and the implicit state move is a redesign (one state key per stack across many state accounts).

### 2.2 Seam audit

Every Enterprise row in the `01-overview.md` catalogue. Columns: component | seam the Demo needs | specified in docs? | correct against current Azure? | failure if missing | phase that must build the Demo side of the seam.

| Component | Seam needed | Specified? | Correct? | Failure if missing | Demo phase |
| --- | --- | --- | --- | --- | --- |
| Azure Firewall (hub) | Reserve `AzureFirewallSubnet` in hub VNet; `outbound_type` module input accepts `userDefinedRouting`; `firewall_private_ip` input | **No reservation** in the `03-networking.md` hub subnet table | [CONFIRMED] `AzureFirewallSubnet` must be named exactly that and is not visible in the table. The `network` module interface accepts `outbound_type` and `firewall_private_ip` (good), but the hub VNet subnet list has to also reserve the `/26` range. Without the reservation, `hub/firewall` lands in `10.0.0.0/20` free space that was quietly re-used by a later stack. | AKS cluster plus firewall both try to grab the same block, or no block is big enough | 3 (hub network) |
| VPN Gateway | Reserve `GatewaySubnet`; `use_remote_gateways` on spoke peerings behind a flag | Reserved (`10.0.0.64/27`) in hub table; `use_remote_gateways` documented | OK | — | 3 |
| DNS Private Resolver | Reserve inbound and outbound delegated subnets | Reserved (`10.0.0.192/28`, `10.0.0.208/28`) | OK (both are `/28`, which meets the service minimum; sometimes `/27` is recommended for growth) | Service refuses creation | 3 |
| DDoS Network Protection | `ddos_protection_plan_id` module input, null in Demo | Documented in ADR 0001 | OK | — | 3 |
| Front Door Premium | AGC exposes its internal LB ID; spoke network has NSG rule allowing `AzureFrontDoor.Backend` behind a `front_door_only` flag | Documented in ADR 0001 | OK but see SA-07 (no record of the `X-Azure-FDID` header check at origin lock — NSG-only origin lock is a weaker guarantee than Microsoft documents) | WAF bypass by direct AGC PIP call | 4 |
| Zone redundancy for AKS | `zones` module input as a list, populated from profile | Documented | OK, but one-way door (SA-08) | — | 3 |
| Zone-redundant HA PostgreSQL | `high_availability.mode = "ZoneRedundant"` set at create; `backup.geo_redundant = "Enabled"` set at create | Documented | **Partial** — the seam is the module input. SA-02: the Demo path to Enterprise prod with existing data is broken because the Demo prod has no geo-backup to restore from. Fix: either geo-backup on in Demo prod too (cost impact to check), or a documented `pg_dump` cutover in `enterprise-rollout.md` | Data lost on rebuild | 4 |
| Azure Managed Redis (Balanced B10+) | New module `terraform/modules/redis`; private endpoint in `snet-prod-endpoints` | **Module not listed** anywhere in the tree today | [CONFIRMED by absence] | `prod/redis` stack cannot plan — Enterprise rollout step 4 fails | 4 (seam) / Enterprise rollout (apply) |
| ACR geo-replication | ACR module takes `georeplications` list | Not shown; ADR 0001 implies the module has it | [INVESTIGATE] — not visible in docs | Enterprise rollout fails or runs single-region with no DR | 3 |
| Front Door + AGC Private Link | AGC internal LB supports a Private Link Service; lock the public PIP with NSG and `X-Azure-FDID` | AGC-internal-LB id as output is documented; PLS annotation not explicitly listed for AGC (annotation shown for the observability stores in doc 12) | [INVESTIGATE] — AGC supports PLS but confirm via live Azure test (one-off spike) | WAF bypass; direct AGC access | 4 (seam) |
| `hub-dr`, `prod-dr` | Separate folders, `dr` profile, mirrored CIDRs | Not present in the current tree; shape documented in 13 | OK as shape, missing as folders — acceptable because ADR 0001 permits Enterprise folders to arrive in later phases | — | later |
| Data spoke (Fabric) | `vnet-data` CIDR; `snet-data-gateway` delegated to `Microsoft.PowerPlatform/vnetaccesslinks`; PE from data to prod PG | Documented in doc 3 | OK, but the PowerPlatform delegation is the correct delegation name for `vnetaccesslinks`; verify in a spike because Microsoft has renamed this surface area over time | — | Enterprise only |
| Azure Managed Grafana | Hub resource group owns the workspace; managed private endpoint to a PLS in front of Prometheus/Loki/Tempo | Documented in 12 | OK; PLS annotation on the in-cluster Service is still the right pattern | — | migration step |
| Sentinel | Connect Log Analytics workspace to Sentinel | Not shown explicitly; implied by LAW design | OK | — | Enterprise |
| Customer-managed keys | PostgreSQL, Storage, disk encryption set, etcd KMS plugin on AKS | Accepted risk, module seam not shown | **Missing seam** — SA-09 | CMK is a creation-time setting on PostgreSQL; a customer that needs CMK on day one cannot flip it later without a new server | 4 (seam) |
| Encryption at host | `enable_host_encryption = true` on every pool | Shown as module default in doc 4 | OK | — | 3 |
| mTLS between services | Cilium mutual auth or service mesh; not in managed Cilium | Accepted risk | OK | — | Enterprise |
| VNet flow logs with Traffic Analytics | NSG module accepts a `flow_log` block; monitoring storage account; LAW link | **Not shown** anywhere | **Missing seam** — SA-10 | Enterprise rollout cannot enable flow logs without module code changes | 3 |
| Automated remediation agent | Not a Terraform surface; policy-check framework | Design in 16 | OK as design; no seam needed in Terraform | — | Enterprise |
| Azure Arc, GPU pool, air-gapped | New stacks | Not in Demo scope | OK | — | Enterprise |

**Summary of the seam audit:** 4 missing seams (`AzureFirewallSubnet` reservation, `redis` module, CMK module inputs, VNet-flow-logs module inputs) + 2 to confirm with a spike (ACR geo-replication inputs, AGC Private Link Service support). None is a *design* problem; all are *implementation* gaps that must be closed in the phase that builds each module. The ADR 0001 claim "**validated, never deployed**" holds only if every Enterprise module has at least the mock-provider `terraform test` + the Conftest rules that exercise its tags. Today the modules themselves are not written — ADR 0001 says they will be. The review's role is to flag that at the end of phase 4 (the last live phase per ADR 0010), the Enterprise modules must *all* exist, otherwise the claim degrades to "designed on paper, no CI coverage".

### 2.3 One-way-door register

Columns: decision | Demo value | Enterprise value | how to change it | notes.

| # | Decision | Demo | Enterprise | Change class | Notes |
| --- | --- | --- | --- | --- | --- |
| D1 | `profile` scope | Single `profile = "demo"` in `root.hcl` | per-env in `env.hcl` | **Small code change — SA-01, before phase 1** | Today a single switch can't deliver "prod is Enterprise, dev is Demo", which is the typical real customer rollout. |
| D2 | `subscription_id` source | Single `ARM_SUBSCRIPTION_ID` env var | per-env env var (`ARM_SUBSCRIPTION_ID_<ENV>`) or direct value in `env.hcl` | **Small code change — SA-03, before phase 1** | Current shape forces one-sub-at-a-time plan runs; cannot multi-apply across envs in one workflow. |
| D3 | Terraform state layout | Single storage account `sttfstateplatform`, one state key per stack | One state account per subscription, in its subscription's resource group | **Medium — SA-04, before phase 1 or a documented migration in `enterprise-rollout.md`** | `bootstrap.md` and `enterprise-rollout.md` disagree on this; the former has one `terraform/bootstrap/`, the latter assumes `terraform/bootstrap/<env>/`. Resolve before phase 1. |
| D4 | Hub VNet CIDR | `10.0.0.0/20` | Same | OK but see D5 | The hub holds AzureFirewallSubnet, GatewaySubnet, resolver, bastion, mgmt-nodes, shared PE, runner. With Enterprise adds (Firewall /26, DNS resolver /28 ×2, VPN /27 already reserved), `/20` is tight. Count the free bits yourself; the current table uses `0.0.0.0/20 → 0.0.3.255` with ~3.5 KiB of free space. Firewall needs `/26` and AzureFirewallManagementSubnet (if Firewall Basic ever) another `/26`. OK today, but no room for anything else. |
| D5 | Spoke VNet CIDR | `10.0.16.0/20` (dev), `10.0.32.0/20` (prod) | Same | OK for 251 nodes/cluster (CNI Overlay) | Scenarios B and C may need >251 nodes per cluster — pod-per-node density on `Standard_D4as_v5` with `max_pods = 250` is fine. Verify in Enterprise sizing. |
| D6 | DR region CIDR | `10.1.0.0/14` | Same | OK but see note | A customer with on-prem `10.0.0.0/8` will conflict. Document CIDR *families* so a customer can renumber per site. |
| D7 | AKS network plugin | `azure` + overlay + Cilium dataplane | Same | OK; locked at creation | Module interface locks all three correctly. |
| D8 | AKS pod CIDR | Not stated; `192.168.0.0/16` default or the stated-in-doc-3 value | Same | OK | Default overlay pod CIDR is in fact `10.244.0.0/16` for Azure CNI Overlay; doc 03 says `192.168.0.0/16` — [INVESTIGATE] whether doc or implementation is authoritative. |
| D9 | AKS `outboundType` | `userAssignedNATGateway` | `userDefinedRouting` | **Rebuild** — AKS property is fixed at creation | Documented in ADR 0001 seams table; handled by `enterprise-rollout.md` step 6. OK for a platform without application state in-cluster. |
| D10 | AKS `zones` | `["1"]` | `[1,2,3]` | **Rebuild** — property fixed at creation | OK; same note as D9. |
| D11 | AKS private DNS zone | Hub-owned BYO zone `privatelink.<region>.azmk8s.io` | Same | OK, strong choice; cross-sub role assignments needed | The identity needs Private DNS Zone Contributor on the zone at a different subscription scope — supported, but verify in a spike for the real Enterprise cross-subscription path. |
| D12 | AKS system pool | 1 node, spot in Demo | 3 nodes, on-demand | **Rebuild** if `node_pool` system changes; but adding pools is online | OK as documented. |
| D13 | AKS SKU tier | `Free` | `Standard` with Uptime SLA | **Online** — can be changed in place | OK. |
| D14 | PostgreSQL SKU family | `B_Standard_B1ms` (Burstable) | `GP_Standard_D2ds_v5` (General Purpose) | **Rebuild** — tier family change is a new server | OK. Burstable + HA is not supported; Fabric mirroring also requires GP/MO + PG 17+ (doc 15). Call that out in the rollout runbook. |
| D15 | PostgreSQL HA mode | Off | `ZoneRedundant` | **Rebuild** — HA mode fixed at creation | OK. |
| D16 | PostgreSQL geo-redundant backup | Off | **On, must be set at creation** | **Rebuild + migration** | **SA-02** — the migration path for existing data is `pg_dump` / logical replication to the new Enterprise server, because the Demo server has no geo-backup to restore from. `enterprise-rollout.md` implies "geo-restore the previous Enterprise backup" — which does not exist in the Demo. Fix the doc. |
| D17 | PostgreSQL private endpoint vs VNet injection | Private endpoint (recommended) | Same | OK | Doc 3 is clear this is PE, not VNet injection. |
| D18 | PostgreSQL auth | Entra ID by default, password for Saleor (ADR 0007) | Same | OK | ADR 0007 is clear. |
| D19 | PostgreSQL version | Not stated explicitly; "pin Enterprise ≥ 17" for Fabric mirroring (doc 15) | Same | OK, state the Demo version to avoid drift | |
| D20 | Storage redundancy | LRS for media | RA-GZRS for prod media, ZRS for monitoring/audit | **Online** (redundancy changes are mostly online between some pairs, but LRS → GRS is supported; LRS → GZRS requires manual conversion) | [INVESTIGATE] whether the chosen LRS → RA-GZRS path is supported in-place or needs a copy — doc 13 says "RA-GZRS for prod media" but does not mention the migration. |
| D21 | ACR SKU | Premium (session-scoped) | Premium (persistent, geo-replicated) | **Online** — add replications post-create | OK; ADR 0006 is clear. |
| D22 | ACR geo-replication | Off | On | **Online** | OK. |
| D23 | Key Vault location + permission model | Persistent, 90-day soft delete, purge protection on, per-env | Same | OK | ADR 0003 is strong — one of the best decisions in the design. |
| D24 | Entra identities | One `mi-ci-<env>` per env, resource-group-scoped | One per sub, subscription-scoped | **Small code change** — but the federated credential subjects are already env-scoped, which is the right shape | OK as shape; the sub-vs-rg scope flip is a variable. |
| D25 | Federated credential subjects | `repo:<owner>/<repo>:environment:<env>` | Same | OK, well-scoped | Limits (20/credential) are nowhere near. |
| D26 | Policy scope | Resource-group scope (Demo); mg-prod (Enterprise) | Variable | OK — well-designed | 04-governance documents this. |
| D27 | Guard 4 scope | Demo subscription | Unassigned or non-prod subscriptions in Enterprise | OK | Documented in `enterprise-rollout.md` step 1. |
| D28 | Budgets | Per env resource group | Per subscription | **Online** — move the assignment scope | OK as shape. |
| D29 | Log Analytics workspace | One central workspace, persistent | Hub-subscription workspace with diagnostic settings from every environment | **Small code change** — but cross-subscription diagnostic settings are supported | OK as shape; call out the cross-subscription role assignment for every spoke's resources. |
| D30 | ArgoCD and mgmt cluster location | Hub VNet, mgmt cluster rebuilt per session (ADR 0011) | Hub subscription, mgmt cluster either rebuilt per session (not realistic for Enterprise) or persistent | **Significant** — SA-11 | For Enterprise, a persistent mgmt cluster is operationally the norm. ADR 0011 locks "rebuilt per session" for cost; it needs an Enterprise variant that keeps it running. |
| D31 | Region | West Europe + North Europe DR | Same | OK | Good choice — both have zones; doc 13 explains the rejection of Germany West Central. |
| D32 | Azure Managed Redis tier floor | Balanced B10 | Same | OK | Celery non-clustered rule correctly drives the floor (doc 10). |
| D33 | Front Door + AGC origin lock | NSG rule on AGC PIP only | NSG rule + `X-Azure-FDID` check at origin | **Small addition** — SA-07 | NSG from `AzureFrontDoor.Backend` service tag does not prove the request came through *your* Front Door profile; the tag covers every Azure customer's Front Door. Add the header check at AGC or at the application. |
| D34 | AGC subnet delegation | `/24`, `Microsoft.ServiceNetworking/trafficControllers` | Same | OK | AGC minimum is `/24` and delegation name is correct. |
| D35 | AGC ingress API | Gateway API | Same | OK | |
| D36 | DNS Private Resolver placement | Hub VNet | Same | OK | Not needed without VPN. |
| D37 | Backup vault soft-delete | Off (Demo); On, locked (Enterprise) | On, locked immutability | **Rebuild** on first Enterprise apply | OK. |

**Priority-1 block**: D1, D2, D3 are the three doors to close before phase 1 (SA-01, SA-03, SA-04). D16 (SA-02) and SA-11 are to close before the first real Enterprise rollout.

### 2.4 Single subscription → subscription-per-environment path

Short exercise: trace one apply through the two shapes.

**Today (Demo):**

```
GitHub Actions
  env: plan-dev (declared)
  secrets: ARM_SUBSCRIPTION_ID  = $DEMO_SUB
             ARM_CLIENT_ID      = mi-ci-dev client id
             ARM_TENANT_ID      = tenant
  OIDC federated credential subject: repo:<...>:environment:plan-dev
Terragrunt: reads terraform/live/dev/env.hcl
            → subscription_id = $ARM_SUBSCRIPTION_ID
            → provider.azurerm subscription_id = demo sub
            → backend: storage account 'sttfstateplatform' in demo sub, key 'dev/<stack>/terraform.tfstate'
```

**Enterprise (five subs):**

```
GitHub Actions
  env: plan-dev
  secrets: ARM_SUBSCRIPTION_ID  = $DEV_SUB
             ARM_CLIENT_ID      = mi-ci-dev client id (lives in the dev sub)
             ARM_TENANT_ID      = tenant
  OIDC federated credential subject: repo:<...>:environment:plan-dev
Terragrunt: reads terraform/live/dev/env.hcl
            → subscription_id = $ARM_SUBSCRIPTION_ID_DEV   ← needs renamed env var
            → provider.azurerm subscription_id = dev sub
            → backend: storage account 'sttfstate-dev' in dev sub, key '<stack>/terraform.tfstate' ← new state account
```

What is hard-wired to one subscription today and must move:

- `_global/foundation`: resource groups, OIDC identities, budgets. In the Enterprise layout, identities live in the subscription they act on (one `mi-ci-dev` in the dev sub, not in a shared global sub). Role assignments land in the right sub. Budgets at subscription scope, not RG scope. — **Small change, but cross-subscription Terragrunt dependencies need re-plumbing**. The `_global` folder stays; it provisions *into each sub*.
- `_global/governance`: management groups (tenant-scoped, unaffected). Policy assignments at mg-prod (unaffected). Entra groups, PIM eligibilities (tenant, unaffected). Break-glass accounts (tenant). Guard 4 Deny assignment moves scope per `enterprise-rollout.md` step 1. — **No code change beyond the assignment scope flip**.
- `_global/monitoring`: Log Analytics workspace. Decide: one central workspace receiving cross-sub diagnostic settings (preferred — single pane of glass, Sentinel-friendly), or one per sub (not recommended). — **One central, with cross-sub role assignments for every spoke's resources**.
- `terraform/bootstrap`: today, one state account. In Enterprise, one per sub. `bootstrap.md` needs a per-env replication.
- Policy scope variable: already a variable — OK.
- Guard 4 scope: already variable-friendly — OK.

**Verdict**: not a redesign if SA-01, SA-03 and SA-04 are addressed. State-account layout is the biggest concrete change (SA-04).

### 2.5 Profile granularity

**Today**: `profile = "demo"` is hardcoded in `root.hcl`. The Enterprise rollout step 3 is literally "edit that line". One switch for the whole tree.

**Problem**: a real customer rollout almost always wants `prod = enterprise` with `dev = demo` (cheap dev, prod-grade prod) — the single switch forbids it. Also forbids "turn one environment Enterprise first, test the rollout, then flip the others".

**Fix (SA-01)**: move `profile` from `root.hcl` to `env.hcl`, with a default of `demo`. One line moved, zero running cost. Then `enterprise-rollout.md` step 3 becomes "set `profile = \"enterprise\"` in the env.hcl of each environment you are migrating". Guard 4's scope stays at the sub that still has Demo environments — now that scope is per-environment-sub rather than global.

### 2.6 Guards and evidence

The four guards are each real, each independent, and I do not see a legitimate rollout they would block. `enterprise-rollout.md` step 1 unassigns guard 4 before the Enterprise apply, which is the correct sequence.

**Gap**: mock-provider `terraform test` plans do not prove Azure accepts the apply. Doc 11's "Enterprise claims and their proof" table is honest about that. The *cheapest real-Azure spikes* that would turn the riskiest seams from "designed" to "proven", inside the €500 budget:

| Spike | Target | Hypothesis | Rough cost |
| --- | --- | --- | --- |
| K1 | PostgreSQL GP SKU with zone-redundant HA, created and failed over, then destroyed | "The zone HA failover behaves as the runbook says, in under 2 minutes" | ~€3 per run (2 vCore GP ×2 hours) |
| K2 | AKS cluster with `outboundType = userDefinedRouting` and a stub Azure Firewall, destroyed | "The UDR + Firewall combination is a Terraform-only change from the Demo seams, not a redesign" | ~€4 per run (Firewall ~€0.75/hour ×4 hours plus NAT) |
| K3 | Front Door Premium + AGC via Private Link Service, destroyed | "AGC's internal LB supports PLS and Front Door's managed PE connects; `X-Azure-FDID` can be enforced at the origin" | ~€2 per run (Front Door Premium is a flat fee; test in hours) |

All three fit inside the €500 ceiling. One single run of each proves the three highest-risk seams.

### 2.7 Smallest changes to make in the Demo now (Priority-1 actions)

| ID | Change | Running cost | Priority |
| --- | --- | --- | --- |
| SA-01 | Move `profile` from `root.hcl` to `env.hcl`; default `demo` | €0 | before phase 1 |
| SA-02 | Add a documented `pg_dump` / logical-replication cutover path in `enterprise-rollout.md` between step 5 and step 6, replacing "restore the previous Enterprise geo-backup" | €0 | before first Enterprise rollout |
| SA-03 | Rename `ARM_SUBSCRIPTION_ID` → per-env env vars, or move `subscription_id` into `env.hcl` as a literal (via Terragrunt vault lookup); update `.envrc` template | €0 | before phase 1 |
| SA-04 | Decide and document state-account layout: single central vs per-sub. Update `bootstrap.md` and `enterprise-rollout.md` to agree | €0 | before phase 1 |

---

## 3. Scalability

### 3.1 Proposed SLO target (stated for the record; no doc declares one)

- Public shop availability: **99.9%** monthly.
- Checkout success rate (POST `/graphql` with `checkoutComplete`): **99.95%** of attempts return HTTP 200 within 5 s.
- Dashboard availability: **99.5%** monthly.
- Peak RPS target: see scenarios below.

### 3.2 Workload model

Assumptions (stated so they can be corrected): each DAU makes ~15 catalog interactions (browse, search, product detail), ~0.05 add-to-cart events, ~0.02 checkouts; peak hour carries 10% of daily traffic; cacheable catalog views are ~70% cached at Front Door with appropriate persisted GraphQL queries; everything else lands on Saleor API as POST `/graphql`.

| Signal | A (100k DAU) | B (1M DAU) | C (10M DAU, flash 10×) |
| --- | --- | --- | --- |
| Avg RPS | ~50 | ~500 | ~5,000 (peak bursts 50,000) |
| Peak RPS | ~500 | ~5,000 | ~150,000 (10× flash sale on peak) |
| Read:write ratio | 95:5 | 95:5 | 90:10 (cart traffic dominates during sale) |
| Checkout writes/sec | ~1 | ~12 | ~180 at peak |
| DB TPS (reads + writes, after caching) | ~50 | ~500 | ~5,000 |
| Media egress (GB/day) | ~50 | ~500 | ~10,000 (and a flash-sale spike) |
| Data growth/year (orders + media) | ~50 GB | ~500 GB | ~5 TB |

### 3.3 Request trace and first bottleneck per scenario

Request: `Client → Front Door → AGC → AKS/Cilium → Saleor API (Django/GraphQL) → Redis / PostgreSQL / Blob`.

- **PostgreSQL** is the first ceiling in every scenario. GraphQL is mostly POST, so Front Door caching is a persisted-query/APQ feature that the Saleor API must add (it does not ship with it by default). Without that, nothing is cacheable at the edge and PostgreSQL sees every request.
- **Max connections**: Flexible Server Burstable B1ms = ~85; GP_D2ds = ~100; GP_D4ds = ~250; GP_D8ds = ~400. Built-in PgBouncer helps. Saleor's gunicorn workers × pod replicas × connection-pool size multiplies fast — ~100 connections exhausts quickly in scenarios B and C.
- **Read replicas**: PostgreSQL Flexible Server supports up to 5. Saleor does *not* have a primary/replica split in its ORM; using read replicas requires application changes (django's `DATABASE_ROUTERS`). Not a free win.
- **Search without a search engine**: Saleor uses Postgres full-text search by default. Fine to ~100k products / low QPS. For a 10M-DAU shop, add Meilisearch or Azure AI Search. The platform has no seam for this today.
- **Celery and Redis**: in-cluster Redis in Demo has no persistence. OK for cache; task queue loses jobs on pod restart — for a real shop, Celery results on Redis without AOF/RDB is a known footgun. Enterprise Managed Redis Balanced B10 offers persistence options. OK.
- **AGC**: scales to a documented maximum; watch the per-second new-connection ceiling (which is lower than the request ceiling) during flash sales. Scenario C needs headroom.
- **Front Door**: 95 Gbps egress per profile is a documented ceiling; above that, multi-profile. Scenario C is at the edge of one profile.
- **NAT Gateway SNAT**: per public IP ~64 k ports; 16 PIPs per gateway = 1 M concurrent outbound tuples. Enterprise uses Azure Firewall SNAT instead, which has its own limits (also scaled by additional PIPs). Scenario C needs multi-PIP planning.
- **AKS**: with Azure CNI Overlay + `Standard_D4as_v5` + `max_pods = 250`, a single cluster scales well past 1,000 pods on a hundred nodes. VNet IP exhaustion is not a near concern. Node vCPU **quota** is — default 10 vCPU per family; Enterprise needs a quota increase before any Demo-to-Enterprise rollout.
- **Autoscaler + KEDA ramp**: cluster autoscaler + KEDA react in ~2 minutes to new metrics; AKS node provisioning adds ~2 minutes. A 10× flash-sale ramp that lands in seconds (a marketing campaign going live) will see latency spikes. Mitigate with pre-warmed capacity and VPA.
- **vCPU quota**: shared across environments in single sub is an accepted risk. For Enterprise, per-sub quotas remove it.
- **Concentration in one region**: single-region primary with cold DR (backup-and-restore, RTO hours) is appropriate for scenarios A and B. Scenario C needs warm standby or active-active — a redesign of the data layer (multi-master Postgres, or event-sourced order writes, or Cosmos DB — all large topics).

### 3.4 Verdict per scenario (rests on the design alone)

| Scenario | Verdict | Required changes | Effort | Cost (monthly) |
| --- | --- | --- | --- | --- |
| A (100k DAU) | **Yes with listed changes** | GP_D4ds_v5 PG, PgBouncer on, persisted-queries at Saleor so Front Door can cache catalog, Redis cache for GraphQL responses, a small search index add-on | S | +€200 (over the Enterprise baseline) |
| B (1M DAU) | **Yes with more changes** | GP_D8ds_v5 PG or a read-replica path, Redis Balanced B20, AGC capacity planning, 3–4 NAT PIPs | M | +€1,500 |
| C (10M DAU, 10× flash) | **No, needs redesign** | Multi-region active-passive with asynchronous writes; a dedicated search engine; an event bus for order writes (Debezium / Event Hubs); pre-warmed node capacity ahead of flash sales; CDN-cached catalog with persisted queries; split read and write paths in Saleor | L | +€15,000 and up |

### 3.5 Scale-out roadmap

Each step is "extension" unless noted.

1. **Edge caching** (A → B): persisted GraphQL queries + Front Door caching. **Extension.**
2. **PostgreSQL vertical scaling + PgBouncer** (A → B): SKU flip is a redeploy of the PG resource (rebuild); PgBouncer is built-in. **Rebuild** (data migration via `pg_dump` or logical replication to the new server).
3. **Read replica** (B): add a replica resource; application-side change for Saleor to route reads. **Extension on infra, large on app**.
4. **Search engine** (B): new module (Meilisearch on AKS; Azure AI Search; Elastic on AKS). **Extension on infra; app work to index**.
5. **Redis Balanced B20+** (B): module input change. **Online** (scaling is online for Managed Redis).
6. **Event bus** (C): Event Hubs namespace in hub; Debezium connector on AKS. **Extension (new module).**
7. **Multi-region active-passive** (C): the Enterprise DR is backup-and-restore; a real-time replica + warm standby is *new*. Logical replication to a replica in North Europe, warm `prod-dr` AKS running at a smaller size, Traffic Manager / Front Door routing. **This is where Scenario C stops being extension and becomes redesign** (Priority-1 blocker for anyone promising C from this design).

### 3.6 Load-test plan for scenario A within €500

- **Tool**: k6 (open-source, matches the chart template in doc 21's SLO story and cost-free). Alternative: Azure Load Testing (managed; costs ~€0.80 per 1 vCPU-hour + egress; a 1-hour run of 10 vCPU ≈ €10).
- **Target**: scenario A peak (500 RPS). Mixed journey: 70% browse, 10% search, 15% add-to-cart, 5% checkout.
- **Runner**: k6 in the hub runner, driving traffic *from inside the VNet* via a public DNS name for the Saleor service — close to realistic because the user path is Front Door → AGC. For true edge behaviour, run k6 externally (Azure Load Testing from a different region or GitHub Actions hosted runners with egress).
- **Profile**: 30 min ramp, 30 min sustained, 15 min ramp-down. One run per release of a new Saleor version.
- **Pass/fail**: p95 latency < 500 ms for browse, < 1.5 s for checkout; error rate < 0.1%.
- **Cost of one run**: €0 if k6 runs inside the hub runner (hub runner is a session cost already paid). €10–15 if Azure Load Testing from outside. Each run exercises ~500 RPS × 75 min ≈ 2.25M requests — within AGC's documented ceiling and PG connection count for scenario A's recommended SKU.

### 3.7 Scale changes classified against the no-redesign rule

Every change above is **extension** or **rebuild** except multi-region active-passive and the event-bus for Scenario C, which are **redesign**. Those two are Scenario-C-only; the design is honest that regional DR is backup-and-restore, not warm standby.

**Priority-1 implication**: a design that promises Scenario C must add Scenario-C seams now. Currently the design does not promise C; the review recommends *stating that explicitly* in `01-overview.md` so a hiring manager or customer knows the ceiling.

### 3.8 Shopper-facing tier (storefront gap)

Saleor is **headless**. The design deploys the API, Celery and the dashboard — none of which is a shopper storefront. **Confirmed gap.**

**Proposal (ADR draft)**: add a second workload, `storefront`, built from Saleor's `saleor-storefront` (Next.js) reference or Saleor Paper:

| Decision | Recommendation | Why |
| --- | --- | --- |
| Hosting | **AKS, same as the API**, not Vercel | Keeps everything inside the Azure landing zone, uses the private path through AGC, no third-party egress for a regulated customer. Vercel is a better DX but a worse compliance story. |
| Framework | Next.js with ISR + persisted GraphQL queries | ISR serves most catalog pages from the edge; persisted queries let Front Door cache product reads |
| Caching model | Front Door caches static assets + ISR-generated HTML; Redis caches session; cart and checkout bypass all caches | Correct cache boundaries prevent "buy-a-stale-price" and "someone-else's-cart" incidents |
| Front Door caching rules | Rule 1: cache `GET /` and `GET /products/**` 60 s; Rule 2: no-cache `GET /cart`, `GET /checkout`, `POST /graphql`; Rule 3: cache `GET /_next/static/**` 1 year | Standard Jamstack rules; makes catalog reads nearly PostgreSQL-free |
| Non-clustered Redis for Celery | Keep Balanced B10 as floor; scale to B20 at scenario B | Celery doesn't do Redis Cluster; doc 10 already captures this |

The design currently has **no HTTPRoute for a storefront**, no chart, no release pipeline. For a portfolio, writing the ADR + a minimal Next.js chart in phase 4 would close the gap in ~1–2 extra sessions. For a customer rollout, this is the first application-side deliverable.

---

## 4. Scorecard

| Dimension | Rating | One-line reason |
| --- | --- | --- |
| Governance and CAF fit | 4.5 / 5 | Mgmt groups, scoped policy, PIM, OIDC-federated CI, exemptions with expiry; one of the strongest facets. |
| Network topology | 4 / 5 | Hub-and-spoke with private DNS and AGC is textbook-correct; missing explicit `AzureFirewallSubnet` reservation and DNS Private Resolver growth to `/27`. |
| IaC and Terragrunt discipline | 4.5 / 5 | Dependency graph, deployment list, `exclude` block, mock outputs with restricted actions, module version pinning — mature. |
| Testing | 4 / 5 | Unit + plan-policy + smoke + drift is a proper pyramid; integration tests run only on module tag which is pragmatic. Missing a load-test rig and a real-Azure spike budget. |
| Security — identity | 4.5 / 5 | OIDC per env, PIM fallback plan tested first, break-glass monitoring, Key Vault persistent with purge protection — textbook. |
| Security — network and admission | 4 / 5 | Default-deny, Pod Security Standards restricted + Kyverno, images-by-digest-signed+attested, ACR-only. No egress filtering in the Demo (accepted). No L7 policies in-cluster (managed Cilium limit; AGC/Kyverno fill). |
| Security — detection | 2.5 / 5 | Defender foundational CSPM only; no Sentinel; alerts are targeted, not SIEM-grade. OK for Demo, below bar for a regulated Enterprise promise. |
| Supply chain | 5 / 5 | SBOM + keyless Cosign + SLSA provenance verified by Kyverno for workload namespaces, platform-namespace split handled honestly — gold standard for a one-engineer design. |
| Data and backup | 3.5 / 5 | Timed restore session design is strong; the zone-HA + geo-restore path for the Enterprise migration is undercooked (SA-02). DR is backup-and-restore only — appropriate for A/B, insufficient for C. |
| Scalability | 2.5 / 5 | No stated SLO; no load-test rig built; design is single-region, single-writer PG. Suitable for 100k DAU with changes, unsuitable for 10M DAU + flash sales without a redesign that is not scoped. |
| Cost and FinOps | 4 / 5 | Tight per-hour accounting, Azure-side leftover alert, Infracost + OpenCost, honest Enterprise estimate (but for Scenario A/B sizing, not C). |
| Operational excellence | 4 / 5 | Teardown order, policy-propagation wait, "rebuild from code" discipline, up/down scripts that refuse to leave orphans. `_global` layer is a clean idea. |
| Developer experience | 3.5 / 5 | Golden path is coherent; `platform-service-template` and `platform-chart` are *planned, not built* so a reviewer only sees one consuming workload (Saleor). |
| Build readiness | 4 / 5 | Phases 1–4 can be built from the docs with only a handful of open implementation details. Enterprise rollout is credible with SA-01..04 closed. |
| Over-engineering vs gaps | 4 / 5 | Few gaps hidden; ADR 0010 is honest about what is not built; one gap (storefront) is a real one for an e-commerce platform. |

---

## 5. Findings

Sort: batch (R1 → R4), then severity (blocker → high → medium → low).

| ID | Severity | Profile | Dimension | Finding | Evidence | Recommendation | Effort | Tag | Batch | Decision |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| SA-01 | blocker | both | Demo→Ent / profile granularity | `profile = "demo"` is hardcoded in `root.hcl`, so a single flip migrates every environment at once. A real customer rollout wants `prod = enterprise` with `dev = demo` first. | `terraform/live/root.hcl` (shape in `05-iac-terragrunt.md:103-121`); `enterprise-rollout.md:18-22` | Move `profile` from `root.hcl` to each `env.hcl`, default `demo`. Update `enterprise-rollout.md` step 3. | S | [RECOMMENDATION] | R1 | |
| SA-02 | high | Enterprise | Demo→Ent / data migration | `enterprise-rollout.md` step 6 says "restore PostgreSQL data from the geo-restore of the previous Enterprise backup". The Demo prod PG has geo-backup off, so no such backup exists during the first migration. | `enterprise-rollout.md:23`; `13-storage-backup-dr.md:78-88` (Demo geo-backup off); `01-overview.md:109-110` | Document a `pg_dump` / logical-replication cutover path, or turn geo-backup on in Demo prod and include the small ongoing cost. | S (doc) or M (code+cost) | [CONFIRMED] | R1 | |
| SA-03 | blocker | both | Demo→Ent / subscription path | `subscription_id = get_env("ARM_SUBSCRIPTION_ID")` in every `env.hcl`: one env var cannot serve 5 subscriptions in one workflow run. | `05-iac-terragrunt.md:167-174` | Per-env env var (`ARM_SUBSCRIPTION_ID_<ENV>`) or move `subscription_id` into `env.hcl` as a literal (loaded by Terragrunt from a vault). Update `.envrc` template. | S | [RECOMMENDATION] | R1 | |
| SA-04 | high | both | Demo→Ent / state layout | `bootstrap.md` creates one state storage account; `enterprise-rollout.md` preconditions say "each with its own state storage account bootstrapped by `terraform/bootstrap/<env>/`". The `<env>` folder is not in the tree and the two docs disagree. | `bootstrap.md:51-78`; `enterprise-rollout.md:11` | Decide: single central state account vs per-sub. If per-sub, add `terraform/bootstrap/<env>/` folder shape; update both docs. | M | [CONFIRMED] | R1 | |
| SA-05 | high | Enterprise | seams / module gaps | ADR 0001 relies on every Enterprise module being in `terraform/modules/` with mock-provider tests. At end-of-phase-4, several modules (Azure Firewall, VPN Gateway, DNS Private Resolver, DDoS, Front Door, Managed Redis, hub-dr/prod-dr shapes, data spoke, Fabric, Purview) must all exist and be CI-green. Today they are not written. | `0001-enterprise-modules-in-repo.md:9` ("validated, never deployed"); `19-portfolio-delivery-plan.md:20` (Enterprise written alongside Demo in each phase) | Add Enterprise module authoring to each Demo phase's acceptance criteria; a phase does not close until the matching Enterprise modules also pass mock-provider tests + Conftest. | M | [RECOMMENDATION] | R2 | |
| SA-06 | high | Enterprise | seams / Firewall subnet | `AzureFirewallSubnet` is not reserved in the hub VNet subnet table. The name is mandatory and the `/26` size is the Azure minimum. | `03-networking.md:46-57` (hub VNet subnet table) | Add `AzureFirewallSubnet = 10.0.3.0/26` (or equivalent) to the hub subnet table, behind a `firewall_enabled` module flag, so the seam is a reservation not a creation. | S | [CONFIRMED] | R2 | |
| SA-07 | high | Enterprise | seams / Front Door origin lock | Doc 3 locks the AGC PIP with `AzureFrontDoor.Backend` service tag. That tag covers *every* customer's Front Door, so another Azure customer's Front Door could theoretically reach the AGC. The documented belt-and-braces (`X-Azure-FDID` header check) is not shown anywhere. | `03-networking.md:232`; `11-security.md:90` | Require the `X-Azure-FDID` header check at AGC (via HTTPRoute header match) or at the application; document in the Front Door rollout seam. | S | [CONFIRMED] | R2 | |
| SA-08 | medium | Enterprise | one-way door / AKS zones and outboundType | AKS `zones` and `outboundType` are fixed at creation; `enterprise-rollout.md` step 6 documents the rebuild. The data loss case is empty because no cluster-local state is held — but the design never tests the rebuild. | `enterprise-rollout.md:23`; `ADR 0001` seams table (Enterprise plug-in column) | Named spike K2 (see §2.6): create an AKS with `outboundType = userDefinedRouting` once and destroy it, inside the €500 budget, so the one-way is proven once. | S | [INVESTIGATE] | R1 | |
| SA-09 | medium | Enterprise | seams / customer-managed keys | CMK is in the "accepted risks" table but there is no module-input seam. CMK on PostgreSQL is a creation-time setting; a customer that needs CMK on day one cannot flip it later without a new server. | `11-security.md:180-183` | Add a `cmk_key_id = null` input to the PG, Storage and disk modules; profile-switchable. | S | [RECOMMENDATION] | R2 | |
| SA-10 | medium | Enterprise | seams / VNet flow logs | VNet flow logs with Traffic Analytics are documented as Enterprise but no module takes a `flow_log` block and no seam exists. | `04-governance-enterprise-layer.md:91` | Add `flow_log = null` to the `network` module; populated by the Enterprise profile. | S | [RECOMMENDATION] | R2 | |
| SA-11 | high | Enterprise | reliability / mgmt cluster | ADR 0011 locks "mgmt cluster rebuilt per session" for cost. An Enterprise customer will not accept a 15-minute management-cluster rebuild; ArgoCD, Grafana and Prometheus going away nightly is not viable for prod on-call. | `0011-hub-rebuilt-per-session.md` | Document an "Enterprise profile keeps `_global/mgmt-cluster` persistent with `prevent_destroy`" variant. Call it out in the enterprise-rollout runbook as the first non-trivial operational change. | M | [RECOMMENDATION] | R2 | |
| SA-12 | medium | Enterprise | seams / ACR geo-replication | ACR module must accept a `georeplications` list; not visible in the docs. | `01-overview.md:116` ("Regional DR"); `13-storage-backup-dr.md:111-113` | Add `georeplications = []` input; populated by the Enterprise profile. | S | [INVESTIGATE] | R2 | |
| SA-13 | high | both | workflow / timed restore in a session | The *restore test session* design is good, but has never been run in CI. First run will likely take longer than the 2-hour budget because Azure Backup for AKS restore timing is variable. | `13-storage-backup-dr.md:234-281` | Timebox the first restore test session; capture actual wall-clock in `docs/dr/results.md`. Allow for a second session to finish AKS restore if needed. | S | [RECOMMENDATION] | R3 | |
| SA-14 | medium | both | workflow / policy propagation | `scripts/smoke/wait-for-policy.sh` is designed but not shown. The `_global/governance` apply has no gate preventing phase 3 starting before policy is live. | `04-governance-enterprise-layer.md:55-60`; `bootstrap.md:93-104` | Acceptance test: write the script in phase 2 acceptance criteria; phase 2 does not close until it runs green. | S | [RECOMMENDATION] | R3 | |
| SA-15 | medium | Demo | workflow / dev → prod promotion | ADR 0010 Option A says phase 5 is "recorded, not live". The dev → prod digest-promotion workflow is documented, but running it once in a recorded session is below "proven in CI". | `0010-delivery-scope.md`; `08-deployment-workflow.md:261-298` | Accept as an ADR-0010 constraint; name the one recorded session explicitly as the "promotion-demo" line in the cost estimate (already done). Add an explicit acceptance test in phase 4 that includes the promotion workflow dry-run without the apply. | S | [RECOMMENDATION] | R3 | |
| SA-16 | medium | both | ops / RTO measurement | `up.sh` is designed to log duration (doc 13 "Proving recovery"), but the RTO figures in doc 13 are all design targets today. No measured RTO exists yet. | `13-storage-backup-dr.md:60-72` | Add "every session logs `up.sh` duration into `docs/dr/results.md`" as a phase-3 acceptance test. | S | [RECOMMENDATION] | R3 | |
| SA-17 | low | both | docs / pod CIDR default | Doc 3 says Azure CNI Overlay default pod CIDR is `192.168.0.0/16`. Azure's documented default is `10.244.0.0/16`. Either the code will set `192.168.0.0/16` explicitly (fine, state so) or the doc is wrong. | `03-networking.md:40` | Clarify: explicit value used by the module, or correct the default statement. | S | [INVESTIGATE] | R3 | |
| SA-18 | low | both | docs / DNS Private Resolver subnet size | `/28` is the Azure minimum for resolver endpoints, but `/27` is the common recommendation for growth. Not critical for Enterprise rollout. | `03-networking.md:53-54` | Consider `/27` in the hub reservation. | S | [RECOMMENDATION] | R3 | |
| SA-19 | low | both | docs / `_global/foundation` scope | `_global/foundation` uses the engineer's own rights (subscription-wide Owner) to apply. Described as the gap in the single-sub model. Call out explicitly in the enterprise-rollout.md that `_global/foundation` runs once per *subscription* in Enterprise. | `02-subscription-model.md:26`; `05-iac-terragrunt.md:53` | Add a line: "In the Enterprise layout, `_global/foundation` runs once per subscription with per-sub `env.hcl`." | S | [RECOMMENDATION] | R3 | |
| SA-20 | low | Demo | docs / Entra P2 fallback | The fallback test is a strong idea, but written in doc 11 only, not referenced from phase-1 acceptance in doc 19. | `11-security.md:29-32`; `19-portfolio-delivery-plan.md:12` | Add "pre-trial P2 fallback test recorded in `docs/dr/results.md`" to phase 1b acceptance criteria (already partially mentioned). | S | [RECOMMENDATION] | R3 | |
| SA-21 | high | Enterprise | scale / storefront gap | Saleor is headless; the design deploys API + Celery + dashboard but no shopper storefront. This is an e-commerce portfolio with no shop UI. | `10-workload-contract.md` (Saleor lists API, worker, dashboard, no storefront); `01-overview.md` component list | Draft an ADR: Next.js storefront as a second workload, hosted on AKS (not Vercel), with Front Door caching rules and persisted-query support. Scope minimal for phase 4. | M | [CONFIRMED] | R4 | |
| SA-22 | high | Enterprise | scale / no stated capacity target | No doc declares an SLO, peak RPS or concurrent user count. The design is a landing zone with a reference workload; without a target, a customer cannot know whether it is sized for 100k or 10M DAU. | all docs | State one SLO target and three scenario sizings in `01-overview.md` or a new `docs/architecture/22-capacity.md`. | S (doc) | [RECOMMENDATION] | R4 | |
| SA-23 | high | Enterprise | scale / PostgreSQL ceiling | Enterprise prod PG is sized `GP_Standard_D2ds_v5`. At scenario B (1M DAU, 5k RPS peak) this is too small — ~100 max_connections, 2 vCore. | `06-deployment-control.md:51-57` (Enterprise sizing table) | State the scaling steps in doc 14 or the capacity doc: D2ds → D4ds → D8ds (rebuild each time). Include the PgBouncer-on default. | S (doc) | [RECOMMENDATION] | R4 | |
| SA-24 | high | Enterprise | scale / read replica caveat | Doc 10 and doc 1 imply "read replica" as a scaling lever. Saleor's Django ORM does not split reads/writes by itself; using a read replica requires application-side changes. | `01-overview.md:110`; `10-workload-contract.md:55-60` | Call out the application work; add an alternative path (Redis cache + persisted queries) that is infra-only. | S | [CONFIRMED] | R4 | |
| SA-25 | high | Enterprise | scale / no search engine seam | At scenarios B and C the Postgres FTS Saleor uses is a ceiling. No search-engine module is in the catalogue. | `10-workload-contract.md:55-60`; `15-data-platform.md` | Add a seam: "search engine module (Enterprise, deferred)". Options: Meilisearch on AKS, Azure AI Search, Elastic on AKS. | S | [RECOMMENDATION] | R4 | |
| SA-26 | medium | Enterprise | scale / flash-sale ramp | Cluster autoscaler + KEDA + AKS node provisioning totals ~4 min cold start. Scenario-C flash sales (10× in seconds) will see latency spikes. | `04-governance-enterprise-layer.md:74`; scale discussion | Document pre-warmed capacity (fixed replica count + buffer nodes) for the hour around a scheduled flash sale; name the ADR. | S (doc) | [RECOMMENDATION] | R4 | |
| SA-27 | high | Enterprise | scale / Scenario C regional shape | Design is single-region primary, cold DR. Scenario C (10M DAU + flash) needs warm standby or active-active. | `13-storage-backup-dr.md:138-143`; `01-overview.md:116` | Either (a) state that the design targets A/B, not C, in `01-overview.md`; or (b) add a Scenario-C ADR with multi-region active-passive design. (a) is cheaper. | S (doc) or L (design) | [RECOMMENDATION] | R4 | |
| SA-28 | medium | Enterprise | scale / NAT and AGC outbound | Scenario B's outbound tuple count, and the per-public-IP SNAT limit, must be planned. One NAT Gateway per VNet with one PIP each supports ~64k concurrent outbound tuples. | `03-networking.md:116-128` | State in capacity doc: Enterprise prod spoke NAT Gateway carries 3–4 PIPs for scenario B, more for C. | S (doc) | [RECOMMENDATION] | R4 | |
| SA-29 | medium | Enterprise | scale / vCPU quota | Doc 2 accepts "quotas shared across environments" as a demo risk. Enterprise with per-env subs still needs an upfront quota ask per sub. | `02-subscription-model.md:23` | `enterprise-rollout.md` preconditions: request quota per subscription before step 5. | S (doc) | [RECOMMENDATION] | R4 | |
| SA-30 | medium | Enterprise | security / Defender for Containers | Defender for Containers only runs "in sessions that demonstrate it". For an Enterprise prod this must be always-on. | `11-security.md:47`; `06-deployment-control.md:33` (`defender = false`) | Enterprise profile sets `defender = true`; cost line added in doc 14. | S | [RECOMMENDATION] | R4 | |
| SA-31 | medium | Enterprise | security / no SIEM | Accepted risk. For a regulated customer (BaFin, health) Sentinel is a floor, not a wish. | `11-security.md:184` | Call out in doc 11 that the "regulated customer" rollout adds Sentinel in phase ≥7, with cost. | S (doc) | [RECOMMENDATION] | R4 | |
| SA-32 | low | Demo | security / state account public endpoint | Accepted risk with exemption. Documented clearly. No action unless the project goes private (see SA-33). | `11-security.md:187` | — | — | [CONFIRMED] | R3 | |
| SA-33 | medium | both | cost / GitHub Actions minutes | Note in doc 14 says "repository public → unlimited Actions". If the repo goes private, the free tier is 2,000 min/mo and session workflows exceed it. | `14-cost-estimate.md:115` | Keep the note; add a check in CI that visibility has not changed, or a release-note reminder. | S | [RECOMMENDATION] | R3 | |
| SA-34 | medium | Enterprise | cost / Enterprise estimate under-sized | The Enterprise €5,260–7,500/month figure sizes for ~100k–1M DAU. A 10M-DAU shop is 3–5× that, driven by PG, multi-region and Front Door bandwidth. | `14-cost-estimate.md:139-160` | State the DAU band the estimate covers; say "Scenario C is 3–5× this or more". | S (doc) | [RECOMMENDATION] | R4 | |
| SA-35 | low | both | reliability / in-cluster Redis loses tasks | Celery queue on in-cluster Redis without persistence loses jobs on pod restart. Demo has no persistence. OK for Demo synthetic data; call out that a real workload with pending-tasks matters would need persistence. | `01-overview.md:111`; `13-storage-backup-dr.md:128-130` | Add a one-liner in doc 10 "Redis": "the Demo in-cluster Redis has no persistence; any workload that treats Redis as a durable queue must enable AOF or move to Managed Redis with persistence". | S (doc) | [RECOMMENDATION] | R3 | |
| SA-36 | low | both | ops / debuggability | Self-hosted monitoring on mgmt cluster + ADR 0011 "mgmt cluster rebuilt per session" means at 3 am there is no persistent Grafana. Azure Monitor alerts + portal are the fallback. Documented. | `12-observability.md` | OK as designed for Demo. See SA-11 for Enterprise. | — | [CONFIRMED] | R3 | |
| SA-37 | low | Demo | docs / module tests scope | Doc 7 "Enterprise modules" says mock-provider tests cover Enterprise too. Test fixtures for Enterprise modules must tag resources `profile = enterprise` so the Enterprise-only Conftest rules are exercised. | `07-testing.md:114-116` | Add this as a module-DoD line. | S | [RECOMMENDATION] | R2 | |
| SA-38 | medium | Enterprise | seams / cross-subscription role assignments | Private DNS zone on hub-sub with cluster-identity in spoke-sub: works, but every cross-sub role assignment adds a provisioning step. `enterprise-rollout.md` does not list them. | `03-networking.md:186`; `08-deployment-workflow.md:113-125` | Add a cross-sub RBAC table to `enterprise-rollout.md` step 4. | S | [RECOMMENDATION] | R2 | |
| SA-39 | low | Demo | docs / "run --all" semantics | Doc 5 uses `terragrunt run --all apply`. `exclude` with `no_run` is recent; a Terragrunt version bump could change behaviour. Doc notes this. OK. | `05-iac-terragrunt.md:235` | — | — | [CONFIRMED] | R3 | |
| SA-40 | low | both | docs / ADR 0004 version pin | ArgoCD pinned to `v2.12.x`. The exec-provider contract has moved between versions; the pin is explicit. OK. | `0004-argocd-exec-provider-auth.md:29` | — | — | [CONFIRMED] | R3 | |
| SA-41 | medium | Enterprise | scale / Front Door caching for GraphQL | Doc assumes "Front Door caches public traffic". GraphQL POST is not cacheable by default; without persisted queries the edge cache is useless for the Saleor API path. | `01-overview.md:101`; `11-security.md:71` | Add a line in doc 10 (Ingress contract for Django behind AGC): "Front Door caching requires persisted GraphQL queries; the Saleor Helm values must enable APQ (`apq_enabled = true`) and the chart exposes the cache keys for Front Door rules". | S | [CONFIRMED] | R4 | |
| SA-42 | low | both | ops / Azure Policy "require-" rules | Rules fire only against `profile = enterprise` resources, so they never fire in the Demo and only fire for real in a future Enterprise apply. Doc 11 is honest about this (Enterprise claims table). Belt-and-braces: a Conftest test with a `profile = enterprise` fixture that *does* fire. | `07-testing.md:131-151`; `11-security.md:166-174` | Already addressed by the plan: ensure the Conftest tests cover both sides. Call out explicitly. | S | [RECOMMENDATION] | R2 | |

Totals: 42 findings. **Blockers**: 2 (SA-01, SA-03). **High**: 15. **Medium**: 17. **Low**: 8.

---

## 6. Contradictions and outdated Azure claims

- **State account layout** (SA-04): `bootstrap.md` says one account; `enterprise-rollout.md` precondition §4 says per-sub.
- **Pod CIDR default** (SA-17): doc 3 says `192.168.0.0/16`; Microsoft's documented Azure CNI Overlay default is `10.244.0.0/16`. Either doc 3 reports the module's explicit value (fine — state so) or the doc is wrong.
- **Entra P2 price**: doc 11 says $9/user/month list, "checked November 2026". Correct for the annual commitment. Monthly commitment is ~20% higher; verify at buy time.
- **Azure Cache for Redis retirement**: "blocked since 1 October 2026, retires 30 September 2028" — consistent with Microsoft's announcement cadence.
- **Essential tier Managed Grafana**: "Essential can no longer be created" — consistent with the recent SKU rationalisation.
- **AGC `/24` minimum**: correct per MS docs.
- **Managed Cilium limitations** (no L7 policies, no FQDN policies, no Hubble): correct, and doc 1 is up to date.
- **PostgreSQL Flexible Server HA on Burstable**: correctly stated as not supported.
- **Fabric mirroring requires GP/MO + PG 14–18**: consistent with MS docs; the recommendation to pin ≥17 for automatic re-mirror after HA failover is good practice.
- **Germany West Central's pair is Germany North, a restricted region**: consistent.

No fabricated or obviously outdated Azure claims. The design has clearly been written with current MS Learn in reach; a handful of items (ADR 0006's `oras cp` preserving digests, the `azurerm` provider 4.20 pin, Container Apps-based runner) are current patterns.

---

## 7. Reconciliation with earlier reviews

The 2026-11 critical review raised nine blockers and many high-severity items. The 2026-12 layer review resolved them layer by layer through ADRs 0001–0011. Reading both after writing §§1–6 above:

**Earlier-review findings that are now resolved and I agree with the resolution:**

- **Scope vs €500 budget** (2026-11 blocker 1) → ADR 0010 "stop after phase 4". Correct resolution. SA-15 and SA-27 inherit this constraint without overturning it.
- **Key Vault naming contradiction** (2026-11 blocker 2) → ADR 0003 "persistent Key Vault in `_global/foundation`". Strong resolution; see §8 strength 3.
- **AKS Private DNS zone ownership** (2026-11 blocker 3) → hub-owned zone in `hub/01-network`, linked to every VNet, cluster identity holds Private DNS Zone Contributor before create (doc 3 and doc 8 now agree). Clean.
- **Hub runner chicken-and-egg** (2026-11 blocker 4) → doc 8 §Where each job runs + `bootstrap.md` + ADR 0006 (ACR session-scoped, ghcr.io upstream + Container Apps runner pulled from ghcr.io by digest). Clean.
- **Claude Code permissions** (2026-11 blocker 5–6) → doc 18 + the `.claude/` templates. Not reviewed here (orthogonal to the SA review).
- **Saleor Entra ID DB auth** (2026-11 blocker 7) → ADR 0007. Correct. SA-only caveat: an annual review date on the ADR to catch psycopg progress.
- **Kyverno "signed from first pod"** (2026-11 blocker 8) → doc 8 §Kyverno enforcement scope: workloads vs platform namespaces. Honest fix.
- **Hub persistent-vs-rebuilt** (2026-11 blocker 9) → ADR 0011. Right for Demo. SA-11 adds the Enterprise variant without overturning the Demo decision.
- **OIDC federated credentials — subject-claim pattern, limits** (2026-11 high 10) → doc 11 "GitHub OIDC federated credentials" table with subjects, limits and non-concerns. Comprehensive.
- **ArgoCD exec-provider to private AKS** (2026-11 high 11) → ADR 0004. Clean.
- **Cost estimate missing items** (2026-11 high 12) → doc 14 "Not priced, watch for" + the Azure-side leftover alert. Clean.
- **Observability vs destroy-nightly; SLO tool; Saleor instrumentation** (2026-11 high 13) → doc 12 "What survives teardown" table + ADR 0009 (Sloth + django-prometheus). Clean.

**Earlier-review findings this review restates because the resolution is a process commitment, not a self-enforcing change:**

- **SA-05** (every Enterprise module must be CI-green by end of phase 4) is the "validated, never deployed" claim of ADR 0001. The resolution is correct; the risk is that phase 4 closes without the Enterprise modules being written, degrading "validated" to "designed on paper". The review recommends adding this as a phase-level acceptance test (R2 batch), not as a new ADR.

**New findings in this review** (not raised in either earlier review):

- **SA-01** profile granularity (one switch, no mixed profiles).
- **SA-02** no geo-restore source for the first Enterprise PostgreSQL migration.
- **SA-03** single `ARM_SUBSCRIPTION_ID` env var cannot serve five subscriptions.
- **SA-04** state-account layout inconsistency between `bootstrap.md` and `enterprise-rollout.md`.
- **SA-06** missing `AzureFirewallSubnet` reservation.
- **SA-07** Front Door origin lock using the `AzureFrontDoor.Backend` service tag alone is weak (covers every Azure customer's Front Door).
- **SA-09, SA-10** missing CMK and VNet-flow-logs module inputs.
- **SA-11** Enterprise variant of ADR 0011 (persistent mgmt cluster).
- **SA-13** restore test session has never been timed against a real session wall-clock.
- **SA-17** pod CIDR default possibly stale.
- **SA-21** storefront gap (headless Saleor, no shopper UI).
- **SA-22** no stated SLO or capacity target in the architecture.
- **SA-23 to SA-28, SA-34, SA-41** scalability-vs-design-shape findings: PG ceiling, read replica caveat, no search engine, flash-sale ramp, Scenario C regional shape, SNAT planning, vCPU quota, under-sized Enterprise cost estimate for Scenario C, GraphQL caching needing persisted queries.
- **SA-30, SA-31** Defender for Containers off by default, no SIEM — accepted risks that this review wants spelled out for the regulated-customer rollout path.
- **SA-38** cross-sub RBAC table missing from `enterprise-rollout.md`.

**Resolutions I would question** (none I would overturn):

- **ADR 0007 (Saleor password auth)**: correct today; carries drift risk. Add an annual review date.
- **ADR 0011 (rebuild per session)**: right for Demo, wrong by itself for Enterprise. SA-11 asks for a variant, not a reversal.

Neither amounts to "the earlier reviews got it wrong" — both are extensions.

---

## 8. What is genuinely strong (max 5)

1. **ADR discipline.** 11 ADRs decided and signed, each with a short summary, options and consequences. The design history is legible, which is rare.
2. **The three guards + Azure Policy** (guard 1–4, ADR 0001). Four independent defences, each real, each tested. One of the strongest Enterprise-vs-Demo controls I have reviewed.
3. **ADR 0003 (persistent Key Vault with same lifecycle in Demo and Enterprise).** The simplest honest way to keep the blueprint claim literally true. Zero running cost. Right move.
4. **Supply chain**: SBOM + keyless Cosign + SLSA provenance verified by Kyverno for workload namespaces, platform-namespace split handled honestly (ADR 0006 and doc 8's Kyverno scope). Gold-standard for a one-engineer design.
5. **Honest vocabulary**: "deployed and validated" / "validated, never deployed" / "not tested" (doc 11 §Enterprise claims and their proof). Rare and welcome.

---

## 9. Top 10 actions

Ordered. Items marked **"before phase 1"** protect the Demo → Enterprise path.

1. **SA-01** — Move `profile` to `env.hcl`. **Before phase 1.**
2. **SA-03** — Per-env `subscription_id` source. **Before phase 1.**
3. **SA-04** — Decide and document state-account layout; make `bootstrap.md` and `enterprise-rollout.md` agree. **Before phase 1.**
4. **SA-22** — State an SLO and capacity target (Scenarios A/B/C) in `01-overview.md` so a reviewer knows the shelf life of the design.
5. **SA-21** — Draft the storefront ADR (Next.js on AKS, Front Door caching, persisted queries).
6. **SA-06** — Reserve `AzureFirewallSubnet` in the hub VNet subnet table (tiny but blocking).
7. **SA-02** — `enterprise-rollout.md` step-6 `pg_dump` / logical-replication cutover path.
8. **SA-11** — Document the Enterprise variant of ADR 0011 (persistent mgmt cluster).
9. **SA-07** — Add `X-Azure-FDID` origin-lock at AGC on the Front Door seam.
10. **SA-27** — Either declare the design does not target Scenario C, or draft a Scenario-C active-passive ADR. Cheaper option is the declaration.

---

## 10. Questions for the architect

1. Is Scenario C a promise of this design, or is this design deliberately sized for A/B? (The answer determines whether SA-27 is "reword a sentence" or "draft an ADR".)
2. What is the `_global/foundation` boundary in Enterprise — one global stack applied to every sub, or one `_global` per sub?
3. Does `enterprise-rollout.md` run once per customer, or once per subscription inside a customer? (Affects the state-account decision in SA-04.)
4. Is the Saleor storefront out of scope for this portfolio, or is it the next workload after the dashboard?
5. The restore test session is a monthly cadence; is one game-day per release (promotion demo session) enough proof of alert → runbook end to end, or is a separate "game-day session" planned?
6. ADR 0010 Option A assumes phases 5–6 are credible because the seams and tests exist. What is the pass bar for that — is it mock-provider tests + Conftest only, or also one of the three real-Azure spikes (K1/K2/K3)?
7. Is there a plan to turn the measured `up.sh` duration into a visible SLO ("portfolio RTO: X min, measured over last Y sessions")?

---

*End of review.*

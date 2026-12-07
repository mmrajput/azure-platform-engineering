# ADR 0011 — The hub is rebuilt per session; `_global` is the only persistent layer

- **Status:** Accepted
- **Decided by:** Mahmood Rajput, 2026-12-05
- **Applies to:** L12 (scope vs budget), [`05-iac-terragrunt.md`](../architecture/05-iac-terragrunt.md) (persistent layer), [`08-deployment-workflow.md`](../architecture/08-deployment-workflow.md) (bootstrap order), [`14-cost-estimate.md`](../architecture/14-cost-estimate.md) (persistent-layer paragraph)

Revised 2026-12-07.

**Terminology note (ADR 0012), 2026-12-07:** "profile" in this ADR refers to the `_profiles/demo.hcl` deployment-list file from the original ADR 0001; that file is replaced by per-environment `env.hcl.stacks` after ADR 0012.

## Decision

The hub (VNet, NAT Gateway, Key Vault PE + zone link, ACR, hub runner, management cluster, observability) is **rebuilt from code at the start of every session and destroyed at the end**. Only `_global/foundation`, `_global/governance` and `_global/monitoring` survive teardown — plus the Key Vaults they contain ([ADR 0003](0003-persistent-key-vault.md)), the ghcr.io canonical image store ([ADR 0006](0006-acr-session-scoped-ghcr-upstream.md)) and the state account. Everything else goes with `down.sh`.

The reason is cost. A persistent hub would carry the per-hour meters of NAT Gateway (€0.13/hour for three gateways, but one would do), ACR Premium (€0.07/hour), the mgmt-cluster node pool (~€0.15/hour on Free tier, €0.70+ on Standard with three zones), observability (Log Analytics daily cap already in `_global/monitoring` so no extra; Prometheus/Loki/Tempo nodes come with the mgmt cluster) and Bastion if left on (€0.26/hour). Minimum ~€0.40/hour running cost means ~€290/month between sessions, well past the €500 project budget on its own.

Against that, rebuild-per-session costs session start time: `up.sh all` takes about 30–40 minutes on a cold start (hub network ~5 min, management cluster ~10–15 min, images mirrored from ghcr.io by `oras cp` ~3–5 min, dev cluster + add-ons ~10–15 min). An interview demo opens with this wait, which is its cost. The restore test session ([Storage, Backup and DR](../architecture/13-storage-backup-dr.md)) amortises that start over 2 hours of actual testing; a normal 10-hour session amortises it over 10 hours of work.

Short summary: *"Only `_global` and the Key Vaults persist. The hub, every spoke and the management cluster come up from code at the start of a session and go away at the end. The 30–40 minute `up.sh` start is the real cost; the €500 project budget is the reason."*

The two rejected alternatives — a persistent hub (burns ~€290/month on meters that are not demo'd) and a persistent management cluster only (keeps the slowest 10–15 minutes, still costs ~€0.15/hour of node, still rebuilds the hub VNet every session so the Private Link PEs need recreating anyway) — both lose cost to no-one's benefit on a single-engineer portfolio.

## Consequences

- **Code impact (phase 3 onwards):** `up.sh all` and `down.sh all` already build and tear down every non-`_global` stack. No new code; this ADR records the decision that constrains later phases from drifting toward "leave the mgmt cluster running overnight". `scripts/check-units.sh` already fails a profile that names an `_global/*` stack for destroy (per [ADR 0003](0003-persistent-key-vault.md)'s `prevent_destroy`).
- **Budget:** net €0. The current cost estimate already assumes this pattern; this ADR locks it in.
- **Reversible:** switching the mgmt cluster to persistent later is a Terragrunt move from `hub/03-mgmt-cluster` to `_global/mgmt-cluster` plus `prevent_destroy`. Not recommended inside this budget.

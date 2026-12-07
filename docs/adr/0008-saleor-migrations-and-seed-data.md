# ADR 0008 — Saleor migrations and seed data: PreSync hook plus a Blob seed restore

- **Status:** Accepted
- **Decided by:** Mahmood Rajput, 2026-12-04
- **Applies to:** L7 (workload contract), [`10-workload-contract.md`](../architecture/10-workload-contract.md) (migrations), [`13-storage-backup-dr.md`](../architecture/13-storage-backup-dr.md) (seed bucket)

Revised 2026-12-07.

**Terminology note (ADR 0001), 2026-12-07:** read "Enterprise" (as edition) as "Enterprise Edition"; the profile-based design is replaced after ADR 0001.

## Decision

Saleor's database migrations run as an ArgoCD **PreSync hook Job** with `hook-weight: "-1"` and `hook-delete-policy: BeforeHookCreation`, so one migrator pod runs before the API or workers start and the hook is replaced cleanly on re-sync. The migration Job's command is `python manage.py migrate --check` first (fast path — exits 0 if nothing to do), then `migrate` only when the check fails.

On every session, the database starts empty. Running the full Saleor migration from scratch plus the sample dataset Saleor ships takes 4–8 minutes of visible session time. To make sessions fast and demos repeatable, a **seed dataset lives in Blob Storage** (`st-seed-<region>/seed/saleor-<version>.sql.gz`, Blob versioning on, per [Storage, Backup and DR](../architecture/13-storage-backup-dr.md)) and the PreSync hook restores it with `pg_restore` before `migrate --check` runs. The restore is idempotent: `pg_restore --clean --if-exists` wipes and reloads. Expected end-to-end: about 30 seconds for the restore plus a no-op `migrate --check`, instead of 4–8 minutes of fresh migrations and manual seeding.

Short summary: *"Migrations are a PreSync hook with hook-weight -1 so they run once, before the app. The dev database starts from a Blob seed dump, not from scratch — 30 seconds instead of 4 minutes per session."*

Two rejected alternatives: running migrations at container start (races between replicas; the 2026-11 review called it out), and shipping the seed as a Helm `ConfigMap` (seed is tens of megabytes compressed, well past the 1 MiB `ConfigMap` limit).

## Consequences

- **Code impact (phase 4):** `gitops/workloads/saleor/chart/templates/migrate-job.yaml` carries the hook annotations above and runs `pg_restore && python manage.py migrate --check || python manage.py migrate`. The seed image bundles a Python entry script that reads a SAS token from the mounted CSI secret (`seed-sas`, platform-generated per [ADR 0003](0003-persistent-key-vault.md)) and downloads the latest `saleor-<version>.sql.gz` from Blob. The storage stack adds the `st-seed` container with Blob versioning and a private endpoint; a one-time workflow (`refresh-seed`) rebuilds the seed when the Saleor version bumps, by running the full migration once against `rg-ci-test` and `pg_dump`-ing the result back to Blob.
- **Budget:** negligible. The seed container holds a few hundred MB of Blob storage (versioned) — under €0.10/month in the persistent layer.
- **Enterprise:** dev and QA use the same seed; prod bootstraps from a real restore drill (see `13-storage-backup-dr.md`), never from the seed. The flag is `use_seed = true` in the Helm values, default `false` for prod.

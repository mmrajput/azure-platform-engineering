# ADR 0007 — Saleor uses a password in Key Vault for PostgreSQL, not Entra ID

- **Status:** Accepted
- **Decided by:** Mahmood Rajput, 2026-12-04
- **Applies to:** L7 (workload contract), [`10-workload-contract.md`](../architecture/10-workload-contract.md) (data services), [`11-security.md`](../architecture/11-security.md) (phase 4 passwordless-data bullet)

Revised 2026-12-07.

**Terminology note (ADR 0012), 2026-12-07:** read "the Demo" as "Base Edition"; the profile-based design is replaced after ADR 0012.

## Decision

Saleor connects to its PostgreSQL Flexible Server with a **username and password**, stored in Key Vault as the platform-generated secret `pg-admin-password` (per [ADR 0003](0003-persistent-key-vault.md)) and mounted into the Saleor pods through the Secrets Store CSI driver. The platform default remains Entra ID authentication — this ADR is the recorded exception, scoped to Saleor only.

The reason is upstream Saleor runs Django with `psycopg` (`psycopg2`/`psycopg[binary]`), and neither has a first-class hook for AAD access-token refresh: the token is a password-shaped string valid for about one hour, after which every pooled connection fails. Making it work would mean a sidecar or an application patch that runs `az account get-access-token` and rewrites the connection string on expiry — a workload-side change the platform cannot ship for an upstream image it only mirrors.

Short summary: *"Platform default is passwordless with Workload Identity. Saleor is the recorded exception because psycopg can't refresh AAD tokens; its password sits in Key Vault, mounted by the CSI driver, rotated by writing a new version."*

The two alternatives — patching Saleor's database layer to refresh the token, or running a connection-proxy sidecar (pgbouncer with a token-refreshing wrapper) — are rejected: the patch forks an upstream image this project only mirrors, and the proxy adds a stateful hop the Demo does not otherwise have. Both are revisited if Saleor upstream adopts first-class AAD refresh or the platform grows a workload that genuinely needs the sidecar.

## Consequences

- **Code impact (phase 4):** `scripts/bootstrap/secrets.yaml` already lists `pg-admin-password` per [ADR 0003](0003-persistent-key-vault.md). The `postgres` module creates the server with password auth enabled alongside the Entra admin (dual-auth mode); the Saleor chart's `SecretProviderClass` mounts the password at `/mnt/secrets/pg-admin-password` and the chart's env renders `DATABASE_URL` from it. Rotation is `seed-vault.sh --rotate pg-admin-password` followed by `terragrunt apply` on `postgres` and a Saleor pod restart.
- **Budget:** €0. Dual-auth mode on PostgreSQL Flexible Server is free; Key Vault reads are inside the free operation grant.
- **Security posture:** doc 11's phase 4 "Passwordless data access by default" bullet now reads "default where the driver supports it; Saleor documented as the exception in this ADR". The Reader-only rule holds: the password never lands in Terraform state (ADR 0003).

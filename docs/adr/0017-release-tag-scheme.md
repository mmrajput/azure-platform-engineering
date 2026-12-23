# ADR 0017 — Release tag scheme: semver prereleases

- **Status:** Accepted
- **Decided by:** Mahmood Rajput, 2026-12-22. Drafted by Claude.
- **Applies to:** every platform release tag and the release-please configuration.
- **Requirement IDs:** OR-03 (change management: every release is traceable to reviewed changes).
- **Relates to:** [19-delivery-plan.md](../architecture/19-delivery-plan.md), which names the phase releases.

## Decision

Phase releases are semver prereleases: **`v0.1.0-a`** for phase 1a, **`v0.1.0-b`** for phase 1b, then normal minor versions from `v0.2.0`. The delivery plan originally named them `v0.1a` and `v0.1b`. Those are not valid semver, so release-please, which the plan requires for changelogs and tags, cannot create them, and Renovate and GitHub release sorting cannot order them.

A semver prerelease sorts correctly (`0.1.0-a < 0.1.0-b < 0.1.0`), keeps the phase letter, and lets release-please create the tag and changelog through `release-as`.

Rejected:

- Plain semver (`v0.1.0`, `v0.1.1`): simplest for release-please, but loses the phase letter and changes the plan's naming more.
- Keeping `v0.1a` and tagging by hand: release-please would only write the changelog, and tools that read versions would not understand the tag.

## Consequences

- `release-please-config.json` sets `release-as` to `0.1.0-a` for the first release. It is updated for each later phase release and removed afterwards.
- `19-delivery-plan.md`, `docs/architecture/README.md`, `bootstrap.md`, the root `README.md` and [ADR 0010](0010-delivery-scope.md) said `v0.1a` and `v0.1b`. They were updated to `v0.1.0-a` and `v0.1.0-b` on 2026-12-22.

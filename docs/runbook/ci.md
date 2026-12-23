# CI Runbook

## CI-01: Branch protection required checks never matched GitHub Actions check runs

**Work item:** AB#17  
**Symptom:** PR showed "Expected — Waiting" for required status checks even after both workflows completed successfully. The merge button stayed blocked.  
**Root cause:** Branch protection was configured using the `contexts` field (Commit Status API). GitHub Actions uses the Check Runs API and does not write to the Commit Status API. The two APIs do not map reliably, so the required checks were never satisfied regardless of workflow outcome.  
**Fix:** Switch from `contexts` to the `checks` array in the branch protection payload, specifying the job name as `context` and `app_id: 15368` (the GitHub Actions app). The job name is what GitHub Actions sets as the check run name — it is just the job key from the workflow YAML (`check`, `lint`), not the display-formatted `workflow / job` string shown in the GitHub UI.

```json
"checks": [
  {"context": "check", "app_id": 15368},
  {"context": "lint",  "app_id": 15368}
]
```

`scripts/setup-branch-protection.sh` applies this configuration.

**Using a different CI app:** Each GitHub App registers check runs under its own `app_id`. If you replace or supplement GitHub Actions with a third-party app (CircleCI, Buildkite, Codecov, etc.), find its app ID with `gh api /apps/<app-slug> --jq '.id'` and use that value instead of `15368`. Mixing sources is fine — each entry in the `checks` array can carry a different `app_id`.

**Commits:** c1e00bf  
**Reproduced on:** 2026-12-18, azure-platform-engineering repo (personal, GitHub Free)

---

## CI-02: Renovate workflow ran but found no repositories to scan

**Work item:** AB#21  
**Symptom:** Renovate workflow completed successfully but logged `WARN: No repositories found - did you want to run with flag --autodiscover?`. No dependencies were detected, no PRs were created.  
**Root cause:** When using a PAT token, Renovate does not automatically read `GITHUB_REPOSITORY` to discover which repo to scan. The GitHub App sets this implicitly; a PAT does not.  
**Fix:** Add `RENOVATE_REPOSITORIES: ${{ github.repository }}` to the workflow env block.

```yaml
env:
  LOG_LEVEL: info
  RENOVATE_REPOSITORIES: ${{ github.repository }}
```

**Commits:** 820bd3e  
**Reproduced on:** 2026-12-18, azure-platform-engineering repo

---

## CI-03: Renovate v45 silently ignored `fileMatch` and `dryRun` in renovate.json

**Work item:** AB#21  
**Symptom:** `gitops/images.lock` was not detected even after Renovate found the repo. `dryRun` had no effect and Renovate opened live branches.  
**Root cause:** Two breaking changes in Renovate v35+ (present in v45 Docker image used by the GitHub Action):
- `fileMatch` renamed to `managerFilePatterns`; v45 auto-migrates it internally but the old name is silently dropped
- `dryRun` moved to global-only config; setting it in `renovate.json` generates a warning and is ignored

The local test used `renovate@39` (npm) which still accepted both old names as aliases, masking the incompatibility.  
**Fix:**
- Replace `fileMatch` with `managerFilePatterns` using `/pattern/` regex delimiters
- Remove `dryRun` from `renovate.json` entirely; pass `RENOVATE_DRY_RUN=full` as an env var in the workflow if a dry run is needed

**Commits:** d9e2303  
**Reproduced on:** 2026-12-18, azure-platform-engineering repo

---

## CI-04: Release PR opened by `GITHUB_TOKEN` gets no required checks

**Work item:** AB#51, AB#38  
**Symptom:** The release PR from `release-please.yml` would show "Expected — Waiting" for `check` and `lint`, and with `enforce_admins` it could not merge.  
**Root cause:** Events caused by the default `GITHUB_TOKEN` do not start other workflows, so the PR's CI never runs.  
**Fix:** `release-please.yml` passes a fine-grained PAT, `RELEASE_PLEASE_TOKEN` (this repository only; Contents and Pull requests read and write; nothing else). `renovate.yml` keeps `RENOVATE_TOKEN`. If release-please fails with a 403 on labels, add Issues read and write to the token.

**Token renewal:** `RELEASE_PLEASE_TOKEN` expires 2027-03-23 (90 days from 2026-12-23). Before then, generate a new token with the same settings and replace the repository secret of the same name.

**Commits:** see PR #53  
**Reproduced on:** 2026-12-22, azure-platform-engineering repo (found in review, before the first release PR)

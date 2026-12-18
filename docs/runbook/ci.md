# CI Runbook

## Issue: Branch protection required checks never matched GitHub Actions check runs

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

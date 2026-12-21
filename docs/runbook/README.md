# Runbook Index

Known issues and fixes encountered during the build, indexed by area and ID.
One entry per distinct root cause. Add a new entry before opening a PR whenever
a bug required investigation before the solution was clear.

## CI

| ID | Issue | Work item |
| --- | --- | --- |
| [CI-01](ci.md#ci-01-branch-protection-required-checks-never-matched-github-actions-check-runs) | Branch protection required checks never matched GitHub Actions check runs | AB#17 |
| [CI-02](ci.md#ci-02-renovate-workflow-ran-but-found-no-repositories-to-scan) | Renovate workflow ran but found no repositories to scan | AB#21 |
| [CI-03](ci.md#ci-03-renovate-v45-silently-ignored-filematch-and-dryrun-in-renovatejson) | Renovate v45 silently ignored `fileMatch` and `dryRun` in renovate.json | AB#21 |

## Bootstrap

| ID | Issue | Work item |
| --- | --- | --- |
| [BOOT-01](bootstrap.md#boot-01-state-storage-account-creation-fails-with-requestdisallowedbyazure-region-not-accepting-new-customers) | State storage account creation fails with `RequestDisallowedByAzure` (region not accepting new customers) | AB#31 |

## MCP Setup

| ID | Issue | Work item |
| --- | --- | --- |
| [MCP-01](mcp-setup.md#mcp-01-azure-devops-mcp-crashes-on-startup-with-syntaxerror-on-v-regex-flag) | azure-devops MCP crashes on startup with SyntaxError on `/v` regex flag | AB#3 |

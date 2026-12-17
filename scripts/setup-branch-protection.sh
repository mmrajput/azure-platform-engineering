#!/usr/bin/env bash
# Run once after this PR merges to make the docs and terraform checks
# required status checks on main. Requires gh CLI and repo admin rights.
set -euo pipefail

REPO=$(gh repo view --json nameWithOwner --jq '.nameWithOwner')
echo "Enabling required status checks on main for ${REPO}"

# GitHub branch protection: require both CI workflows to pass before merge.
# Status check names are "workflow-name / job-name" as shown in the PR checks tab.
gh api "repos/${REPO}/branches/main/protection" \
  --method PUT \
  --header "Accept: application/vnd.github+json" \
  --input - <<'JSON'
{
  "required_status_checks": {
    "strict": false,
    "contexts": [
      "docs / check (pull_request)",
      "terraform / lint (pull_request)"
    ]
  },
  "enforce_admins": true,
  "required_pull_request_reviews": null,
  "restrictions": null
}
JSON

echo "Done. Both checks are now required on main."
echo "Verify at: https://github.com/${REPO}/settings/branches"

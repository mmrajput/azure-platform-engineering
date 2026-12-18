#!/usr/bin/env bash
# Run once to make the docs and terraform checks required status checks on main.
# Requires gh CLI and repo admin rights.
set -euo pipefail

REPO=$(gh repo view --json nameWithOwner --jq '.nameWithOwner')
echo "Enabling required status checks on main for ${REPO}"

# Uses the checks format (app_id: 15368 = GitHub Actions) rather than contexts,
# so branch protection directly matches GitHub Actions check runs without
# relying on the unreliable commit-status compatibility layer.
PROTECTION=$(cat <<'JSON'
{
  "required_status_checks": {
    "strict": false,
    "checks": [
      {"context": "check", "app_id": 15368},
      {"context": "lint", "app_id": 15368}
    ]
  },
  "enforce_admins": true,
  "required_pull_request_reviews": null,
  "restrictions": null
}
JSON
)

echo "${PROTECTION}" | gh api "repos/${REPO}/branches/main/protection" \
  --method PUT \
  --header "Accept: application/vnd.github+json" \
  --input -

echo "Done. Both checks are now required on main."
echo "Verify at: https://github.com/${REPO}/settings/branches"

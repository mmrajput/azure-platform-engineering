#!/usr/bin/env bash
# PreToolUse hook. When the command is `gh pr create`, run the full pre-PR
# check suite and block on any failure. Advisory instructions can be ignored;
# a hook is deterministic.

set -euo pipefail

INPUT="$(cat || true)"
CMD="$(printf '%s' "$INPUT" | python3 -c 'import json,sys;d=json.loads(sys.stdin.read() or "{}");print(d.get("tool_input",{}).get("command",""))' 2>/dev/null || true)"

# Only act on `gh pr create ...`.
case "$CMD" in
  "gh pr create"*) : ;;
  *) exit 0 ;;
esac

ROOT="${CLAUDE_PROJECT_DIR:-$(pwd)}"
cd "$ROOT"

fail() {
  echo "pre-pr.sh: $1" >&2
  exit 2
}

run() {
  echo "pre-pr.sh: running: $*" >&2
  "$@" || fail "failed: $*"
}

# Formatters and validators that work on the whole tree.
command -v terragrunt >/dev/null 2>&1 && run terragrunt hcl fmt --check
command -v terragrunt >/dev/null 2>&1 && run terragrunt hcl validate
command -v terraform >/dev/null 2>&1 && run terraform fmt -recursive -check
command -v tflint     >/dev/null 2>&1 && run tflint --recursive
command -v checkov    >/dev/null 2>&1 && run checkov -d .
command -v conftest   >/dev/null 2>&1 && [[ -d policy ]] && run conftest verify --policy policy

# `terraform test` in each changed module.
CHANGED="$(git diff --name-only origin/main...HEAD 2>/dev/null | grep '^terraform/modules/' | awk -F/ '{print $1"/"$2"/"$3}' | sort -u || true)"
for mod in $CHANGED; do
  [[ -d "$mod" ]] || continue
  echo "pre-pr.sh: terraform test in $mod" >&2
  ( cd "$mod" && terraform test ) || fail "terraform test failed in $mod"
done

exit 0

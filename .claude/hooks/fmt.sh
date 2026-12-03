#!/usr/bin/env bash
# PostToolUse hook for Edit|Write. Formats the file Claude just touched.
# Reads the hook JSON from stdin; failures are non-blocking (exit 0).

set -eu

INPUT="$(cat || true)"
FILE="$(printf '%s' "$INPUT" | python3 -c 'import json,sys;d=json.loads(sys.stdin.read() or "{}");print(d.get("tool_input",{}).get("file_path",""))' 2>/dev/null || true)"

[[ -z "$FILE" || ! -f "$FILE" ]] && exit 0

case "$FILE" in
  *.tf)
    command -v terraform >/dev/null 2>&1 && terraform fmt "$FILE" >/dev/null 2>&1 || true
    ;;
  *.hcl)
    command -v terragrunt >/dev/null 2>&1 && terragrunt hcl fmt --file "$FILE" >/dev/null 2>&1 || true
    ;;
  *.yaml|*.yml)
    command -v yamllint >/dev/null 2>&1 && yamllint -f parsable "$FILE" >/dev/null 2>&1 || true
    ;;
esac

exit 0

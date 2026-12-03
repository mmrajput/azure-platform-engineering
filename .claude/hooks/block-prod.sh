#!/usr/bin/env bash
# PreToolUse hook. Guard against mistakes — NOT a security boundary.
# A determined caller can bypass this (bash -c, sh <(...), writing a script
# and executing it, env prefixes, quoting tricks, etc.). The real boundary
# is the identity Claude Code runs with, which has read-only rights.
#
# Reads the Claude Code hook JSON from stdin, extracts the Bash command,
# and exits 2 (block) when any segment runs a write operation against a
# protected target.

set -euo pipefail

INPUT="$(cat || true)"
CMD="$(printf '%s' "$INPUT" | python3 -c 'import json,sys;d=json.loads(sys.stdin.read() or "{}");print(d.get("tool_input",{}).get("command",""))' 2>/dev/null || true)"

if [[ -z "$CMD" ]]; then
  exit 0
fi

# Split on && ; and pipes into segments and check each one.
# Replace separators with newlines for easy iteration.
SEGMENTS="$(printf '%s' "$CMD" | sed -E 's/&&|\|\||;|\||\&/\n/g')"

block() {
  echo "block-prod.sh: $1" >&2
  exit 2
}

while IFS= read -r seg; do
  # Trim leading whitespace and env-var prefixes (e.g. FOO=bar cmd ...).
  trimmed="$(printf '%s' "$seg" | sed -E 's/^[[:space:]]+//; s/^([A-Za-z_][A-Za-z0-9_]*=[^[:space:]]+[[:space:]]+)+//')"
  [[ -z "$trimmed" ]] && continue

  # First token is the executable; look for a subcommand after it.
  read -r prog sub rest <<<"$trimmed"

  case "$prog" in
    terraform|terragrunt)
      # Look at tokens, not substrings, so a filename containing "apply" passes.
      for tok in $sub $rest; do
        case "$tok" in
          apply|destroy|import|state|run)
            # `terragrunt run --all plan` is fine; block only when run is paired
            # with a write subcommand later in the same segment.
            if [[ "$prog" == "terragrunt" && "$tok" == "run" ]]; then
              for t2 in $rest; do
                case "$t2" in
                  apply|destroy|import|state) block "$prog write op blocked: $trimmed" ;;
                esac
              done
            else
              block "$prog write op blocked: $trimmed"
            fi
            ;;
        esac
      done
      ;;
    kubectl)
      case "$sub" in
        apply|delete|edit|exec|patch|replace|scale|rollout|cordon|drain|uncordon|taint|annotate|label|create)
          block "kubectl write op blocked: $trimmed"
          ;;
      esac
      # Block anything while context is prod, regardless of verb.
      ctx="$(kubectl config current-context 2>/dev/null || true)"
      if [[ "$ctx" == *prod* ]]; then
        block "kubectl context is prod: $trimmed"
      fi
      ;;
    az)
      for tok in $sub $rest; do
        case "$tok" in
          create|delete|update|set|start|stop|restart|purge|login|logout)
            block "az write op blocked: $trimmed"
            ;;
        esac
      done
      ;;
  esac

  # Path-based blocks: prod resource groups and prod/global terraform/live.
  case "$trimmed" in
    *rg-prod-*|*terraform/live/prod/*|*terraform/live/_global/*)
      # Allow read-only inspection (git, cat on files, grep).
      case "$prog" in
        git|cat|less|head|tail|grep|rg|ls|find|wc|awk|sed) : ;;
        *) block "touches prod or _global: $trimmed" ;;
      esac
      ;;
  esac
done <<<"$SEGMENTS"

exit 0

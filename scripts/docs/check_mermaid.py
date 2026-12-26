#!/usr/bin/env python3
"""
check_mermaid.py — validate Mermaid diagram blocks in in-scope markdown files.

Extracts every ```mermaid fence and checks:
  1. The first non-blank line is a recognised diagram type.
  2. Curly braces { } are balanced.

Exits non-zero if any block fails. No external dependencies; no headless browser.
"""

import re
import sys
from pathlib import Path

# ---------------------------------------------------------------------------
# Re-use the same in-scope file list as check_docs.py without importing it,
# so this script stays standalone.
# ---------------------------------------------------------------------------

REPO_ROOT = Path(__file__).resolve().parents[2]

ALWAYS_IN_SCOPE = [
    "README.md",
    "CLAUDE.md",
    "docs/review/README.md",
]

ARCH_DIR = Path("docs/architecture")
ADR_DIR  = Path("docs/adr")
RULES_DIR = Path(".claude/rules")
DIAGRAMS_DIR = Path("docs/diagrams")

OUT_OF_SCOPE = {
    "docs/review/2026-12-azure-sa-triage.md",
}

KNOWN_DIAGRAM_TYPES = {
    "flowchart",
    "graph",
    "sequencediagram",
    "classdiagram",
    "statediagram",
    "statediagram-v2",
    "erdiagram",
    "gantt",
    "pie",
    "journey",
    "gitgraph",
    "mindmap",
    "timeline",
    "xychart-beta",
    "block-beta",
    "quadrantchart",
    "requirementdiagram",
    "c4context",
    "c4container",
    "c4component",
    "c4dynamic",
    "c4deployment",
    "sankey-beta",
    "zenuml",
    "packet-beta",
}

# Matches a fenced Mermaid block: ```mermaid ... ``` (non-greedy, multiline)
MERMAID_FENCE_RE = re.compile(r'```mermaid\n(.*?)```', re.DOTALL)


def in_scope_files() -> list[Path]:
    files = []
    for rel in ALWAYS_IN_SCOPE:
        p = REPO_ROOT / rel
        if p.exists():
            files.append(p)
    for d in [ARCH_DIR, ADR_DIR, RULES_DIR, DIAGRAMS_DIR]:
        dirpath = REPO_ROOT / d
        if dirpath.is_dir():
            files += sorted(dirpath.rglob("*.md"))
    seen: set[Path] = set()
    result = []
    for f in files:
        key = f.resolve()
        rel = str(f.relative_to(REPO_ROOT))
        if key not in seen and rel not in OUT_OF_SCOPE:
            seen.add(key)
            result.append(f)
    return result


def check_diagram(body: str) -> str | None:
    """Return an error string, or None if the diagram looks valid."""
    lines = [l for l in body.splitlines() if l.strip()]
    if not lines:
        return "empty Mermaid block"

    # Skip %%{init: ...}%% front-matter directives — they precede the diagram type.
    content_lines = [l for l in lines if not l.strip().startswith("%%")]
    if not content_lines:
        return "Mermaid block contains only directives, no diagram type"

    # First keyword (before any space or curly) identifies the diagram type.
    first_word = re.split(r'[\s{(]', content_lines[0].strip())[0].lower()
    if first_word not in KNOWN_DIAGRAM_TYPES:
        return f"unknown diagram type {lines[0].strip()!r}"

    # Balanced curly braces (common Mermaid syntax error).
    depth = 0
    for ch in body:
        if ch == '{':
            depth += 1
        elif ch == '}':
            depth -= 1
        if depth < 0:
            return "unmatched '}'"
    if depth != 0:
        return f"unmatched '{{' (depth {depth} at end)"

    return None


def main() -> int:
    errors: list[str] = []
    files = in_scope_files()

    for path in files:
        try:
            text = path.read_text(encoding="utf-8")
        except Exception:
            continue
        rel = str(path.relative_to(REPO_ROOT))
        for i, m in enumerate(MERMAID_FENCE_RE.finditer(text), 1):
            err = check_diagram(m.group(1))
            if err:
                errors.append(f"{rel}: Mermaid block {i}: {err}")

    if errors:
        print(f"{len(errors)} Mermaid error(s):\n")
        for e in errors:
            print(f"  {e}")
        return 1

    diagram_count = sum(
        len(MERMAID_FENCE_RE.findall(p.read_text(encoding="utf-8")))
        for p in files
        if p.exists()
    )
    print(f"Mermaid OK ({diagram_count} diagram(s) in {len(files)} files checked).")
    return 0


if __name__ == "__main__":
    sys.exit(main())

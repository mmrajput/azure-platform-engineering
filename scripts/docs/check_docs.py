#!/usr/bin/env python3
"""
check_docs.py — documentation quality checks for the simplification pass.

Commands:
  facts [--out FILE]              Extract tracked facts from all in-scope files
  diff <baseline.json>            List facts in the baseline absent from the repo now
  links                           Check every relative link and #anchor resolves
  tone [FILE ...]                 List banned-term hits per file (or all in-scope files)
  trace                           Check Requirements: header fields against 00-requirements.md
"""

import sys
import os
import re
import json
import argparse
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[2]

# ---------------------------------------------------------------------------
# In-scope files
# ---------------------------------------------------------------------------

ALWAYS_IN_SCOPE = [
    "README.md",
    "CLAUDE.md",
    "docs/review/README.md",
    "docs/review/2026-12-phase-1a-step-back.md",
]

ARCH_DIR = Path("docs/architecture")
ADR_DIR  = Path("docs/adr")
RULES_DIR = Path(".claude/rules")
WALKTHROUGH_DIR = Path("docs/walkthrough")
DIAGRAMS_DIR = Path("docs/diagrams")

OUT_OF_SCOPE = {
    "docs/review/2026-12-azure-sa-triage.md",
}


def in_scope_files() -> list[Path]:
    """Return all in-scope markdown files relative to REPO_ROOT."""
    files = []
    for rel in ALWAYS_IN_SCOPE:
        p = REPO_ROOT / rel
        if p.exists():
            files.append(p)

    for d in [ARCH_DIR, ADR_DIR, RULES_DIR, WALKTHROUGH_DIR, DIAGRAMS_DIR]:
        dirpath = REPO_ROOT / d
        if dirpath.is_dir():
            files += sorted(dirpath.rglob("*.md"))

    # deduplicate while preserving order
    seen = set()
    result = []
    for f in files:
        key = f.resolve()
        if key not in seen:
            seen.add(key)
            # exclude out-of-scope
            rel = str(f.relative_to(REPO_ROOT))
            if rel not in OUT_OF_SCOPE:
                result.append(f)
    return result


# ---------------------------------------------------------------------------
# Fact extraction patterns
# ---------------------------------------------------------------------------

FACT_PATTERNS = [
    ("req_id",        re.compile(r'\b(FR|NFR|CR|OR|CON)-\d+')),
    ("adr_ref",       re.compile(r'\bADR[\s\-]?0*(\d+)', re.IGNORECASE)),
    ("sa_id",         re.compile(r'\bSA-\d+')),
    ("money",         re.compile(r'[€$]\s*[\d,]+(?:\.\d+)?(?:\s*(?:\/\s*(?:hour|hr|month|mo|year|yr|session|run)))?', re.IGNORECASE)),
    ("number_unit",   re.compile(r'\b\d+(?:\.\d+)?\s*(?:ms|s\b|min\b|hr\b|hours?\b|days?\b|%|req\/s|GB|TB|vCPU|vCPUs|RPS|RPO|RTO|k\b)', re.IGNORECASE)),
    ("cidr",          re.compile(r'\b\d{1,3}(?:\.\d{1,3}){3}/\d{1,2}\b')),
    ("sku",           re.compile(r'\b(?:Standard_[A-Z][A-Za-z0-9_]+|Basic|Standard|Premium|Burstable|General Purpose|Business Critical|D\d+(?:a?ds?)?_v\d)\b')),
    ("verify_marker", re.compile(r'verify:')),
    ("url",           re.compile(r'https?://[^\s\)\]"<>]+')),
    ("backtick_id",   re.compile(r'`[a-zA-Z][a-zA-Z0-9_\-./]{2,}`')),
]


def extract_facts(files: list[Path]) -> dict:
    """Return {fact_type: {value: [rel_path, ...]}}"""
    facts: dict[str, dict[str, list[str]]] = {}
    for f in files:
        rel = str(f.relative_to(REPO_ROOT))
        try:
            text = f.read_text(encoding="utf-8")
        except Exception:
            continue
        for name, pattern in FACT_PATTERNS:
            for m in pattern.finditer(text):
                val = m.group(0).strip()
                facts.setdefault(name, {}).setdefault(val, [])
                if rel not in facts[name][val]:
                    facts[name][val].append(rel)
    return facts


# ---------------------------------------------------------------------------
# facts command
# ---------------------------------------------------------------------------

def cmd_facts(args):
    files = in_scope_files()
    facts = extract_facts(files)
    out = json.dumps(facts, indent=2, ensure_ascii=False)
    if args.out:
        Path(args.out).write_text(out, encoding="utf-8")
        print(f"Wrote {args.out}")
    else:
        print(out)


# ---------------------------------------------------------------------------
# diff command
# ---------------------------------------------------------------------------

def cmd_diff(args):
    baseline_path = Path(args.baseline)
    if not baseline_path.exists():
        print(f"ERROR: baseline not found: {baseline_path}", file=sys.stderr)
        sys.exit(1)

    baseline: dict = json.loads(baseline_path.read_text(encoding="utf-8"))
    current  = extract_facts(in_scope_files())

    losses = []
    for fact_type, entries in baseline.items():
        for val, orig_files in entries.items():
            # A fact is "lost" only if it appears in no current in-scope file
            current_files = current.get(fact_type, {}).get(val, [])
            if not current_files:
                losses.append({
                    "type": fact_type,
                    "value": val,
                    "was_in": orig_files,
                })

    if losses:
        print(f"{len(losses)} fact(s) present in baseline but absent now:\n")
        for loss in losses:
            print(f"  [{loss['type']}] {loss['value']!r}")
            print(f"    was in: {', '.join(loss['was_in'])}")
        sys.exit(1)
    else:
        print("No facts lost.")


# ---------------------------------------------------------------------------
# links command
# ---------------------------------------------------------------------------

def github_slug(heading: str) -> str:
    """Convert a markdown heading text to its GitHub anchor slug."""
    slug = heading.lower()
    slug = re.sub(r'[^\w\s\-]', '', slug)
    slug = re.sub(r'[\s]+', '-', slug.strip())
    slug = re.sub(r'-+', '-', slug)
    return slug


def headings_in_file(path: Path) -> set[str]:
    """Return all GitHub-slug anchors defined in a markdown file."""
    slugs = set()
    try:
        text = path.read_text(encoding="utf-8")
    except Exception:
        return slugs
    # Count duplicate headings for GitHub's de-duplication
    counts: dict[str, int] = {}
    for m in re.finditer(r'^#{1,6}\s+(.+)', text, re.MULTILINE):
        heading = m.group(1).strip()
        base = github_slug(heading)
        counts[base] = counts.get(base, 0) + 1
        n = counts[base]
        if n == 1:
            slugs.add(base)
        else:
            slugs.add(f"{base}-{n - 1}")
    return slugs


def cmd_links(args):
    files = in_scope_files()
    errors = []

    # Pattern: [text](target) or [text]: target
    link_pattern = re.compile(r'\[(?:[^\]]*)\]\(([^)]+)\)')

    for src in files:
        src_rel = str(src.relative_to(REPO_ROOT))
        try:
            text = src.read_text(encoding="utf-8")
        except Exception:
            continue

        for m in link_pattern.finditer(text):
            raw = m.group(1).strip()
            # Skip absolute URLs and mailto
            if raw.startswith(("http://", "https://", "mailto:")):
                continue
            # Split anchor
            if "#" in raw:
                file_part, anchor = raw.split("#", 1)
            else:
                file_part, anchor = raw, None

            # Resolve target file
            if file_part:
                target = (src.parent / file_part).resolve()
                rel_target = str(target.relative_to(REPO_ROOT)) if target.is_relative_to(REPO_ROOT) else file_part
                if not target.exists():
                    errors.append(f"{src_rel}: broken link → {raw!r} (file not found: {rel_target})")
                    continue
                anchor_file = target
            else:
                # Same-file anchor
                anchor_file = src

            if anchor:
                valid_slugs = headings_in_file(anchor_file)
                if anchor not in valid_slugs:
                    errors.append(
                        f"{src_rel}: broken anchor → {raw!r} "
                        f"(#{anchor} not in {str(anchor_file.relative_to(REPO_ROOT))})"
                    )

    if errors:
        print(f"{len(errors)} broken link(s):\n")
        for e in errors:
            print(f"  {e}")
        sys.exit(1)
    else:
        print(f"All links OK ({len(files)} files checked).")


# ---------------------------------------------------------------------------
# tone command
# ---------------------------------------------------------------------------

# Terms banned outside README "About this project"
# Each entry: (label, compiled pattern)
TONE_PATTERNS = [
    ("Demo profile",        re.compile(r'\bDemo\b')),
    ("profile assignment",  re.compile(r'\bprofile\s*=')),
    ("production-grade",    re.compile(r'production-grade', re.IGNORECASE)),
    ("production-ready",    re.compile(r'production-ready', re.IGNORECASE)),
    ("production-style",    re.compile(r'production-style', re.IGNORECASE)),
    ("Interview answer",    re.compile(r'\bInterview answer\b', re.IGNORECASE)),
    ("old model",           re.compile(r'\bold model\b', re.IGNORECASE)),
    ("progress.md ref",     re.compile(r'\bprogress\.md\b')),
    ("Stage 2",             re.compile(r'\bStage 2\b')),
    ("review layer number", re.compile(r'\bL\d+-\d+\b')),
    ("portfolio",           re.compile(r'\bportfolio\b', re.IGNORECASE)),
    ("interview",           re.compile(r'\binterview\b', re.IGNORECASE)),
    ("hiring",              re.compile(r'\bhiring\b', re.IGNORECASE)),
    ("recruiter",           re.compile(r'\brecruiter\b', re.IGNORECASE)),
    ("LinkedIn",            re.compile(r'\bLinkedIn\b', re.IGNORECASE)),
    ("showcase",            re.compile(r'\bshowcase\b', re.IGNORECASE)),
    ("my skills",           re.compile(r'\bmy skills\b', re.IGNORECASE)),
    ("enterprise-grade",    re.compile(r'\benterprise-grade\b', re.IGNORECASE)),
    ("best-in-class",       re.compile(r'\bbest-in-class\b', re.IGNORECASE)),
    ("cutting-edge",        re.compile(r'\bcutting-edge\b', re.IGNORECASE)),
    ("seamless",            re.compile(r'\bseamless\b', re.IGNORECASE)),
    ("robust adjective",    re.compile(r'\brobust\b', re.IGNORECASE)),
    # British spellings → American English (decided 2026-12-08)
    # Patterns skip fenced code, inline code, and URLs (see tone_check_file).
    ("British: licence",    re.compile(r'\blicence\w*\b', re.IGNORECASE)),
    ("British: centre",     re.compile(r'\bcentre[sd]?\b|\bcentring\b', re.IGNORECASE)),
    ("British: behaviour",  re.compile(r'\bbehaviour[s]?\b', re.IGNORECASE)),
    ("British: colour",     re.compile(r'\bcolour\w*\b', re.IGNORECASE)),
    ("British: catalogue",  re.compile(r'\bcatalogue\w*\b', re.IGNORECASE)),
    ("British: defence",    re.compile(r'\bdefence[s]?\b', re.IGNORECASE)),
    ("British: favour",     re.compile(r'\bfavour\w*\b', re.IGNORECASE)),
    # Covers organis*, prioritis*, summaris*, utilis*, optimis*, minimis*.
    # Uses explicit suffixes to avoid false positives (optimism, optimistic).
    ("British: -ise/-isation", re.compile(
        r'\b(?:organis|prioritis|summaris|utilis|optimis|minimis)'
        r'(?:e[sd]?|ing|ation[s]?|er[s]?|able|ably)\b',
        re.IGNORECASE,
    )),
    # Only the British verb forms; avoids flagging analysis/analyst/analytical.
    ("British: analyse",    re.compile(r'\banalyse[sd]?\b|\banalysing\b|\banalyser[s]?\b', re.IGNORECASE)),
    ("British: modell",     re.compile(r'\bmodell(?:ing|ed)\b', re.IGNORECASE)),
    ("British: labelled",   re.compile(r'\blabelled\b|\blabelling\b', re.IGNORECASE)),
    ("British: cancelled",  re.compile(r'\bcancelled\b', re.IGNORECASE)),
]

ABOUT_SECTION_PATTERN = re.compile(
    r'##\s+About this project.*?(?=\n##\s|\Z)', re.DOTALL
)

# Helpers used by tone_check_file to skip non-prose content.
_FENCED_RE     = re.compile(r'^[ \t]*(`{3,}|~{3,})')
_INLINE_CODE_RE = re.compile(r'`[^`\n]*`')
_URL_RE        = re.compile(r'https?://\S+')


def strip_about_section(text: str) -> str:
    """Remove 'About this project' section so tone check ignores it."""
    return ABOUT_SECTION_PATTERN.sub("", text)


def tone_check_file(path: Path, is_readme: bool = False) -> list[dict]:
    """Return list of {label, line_no, snippet} hits."""
    hits = []
    try:
        text = path.read_text(encoding="utf-8")
    except Exception:
        return hits

    check_text = strip_about_section(text) if is_readme else text

    lines = check_text.splitlines(keepends=True)
    in_fence = False
    fence_char = ""

    for lineno, line in enumerate(lines, 1):
        # Track fenced code blocks (``` or ~~~).
        m = _FENCED_RE.match(line)
        if m:
            char = m.group(1)[0]
            if not in_fence:
                in_fence = True
                fence_char = char
            elif char == fence_char:
                in_fence = False
                fence_char = ""
            continue

        if in_fence:
            continue

        # Strip inline code spans and URLs before pattern matching.
        check_line = _INLINE_CODE_RE.sub("", line)
        check_line = _URL_RE.sub("", check_line)

        for label, pattern in TONE_PATTERNS:
            if pattern.search(check_line):
                hits.append({
                    "label": label,
                    "line": lineno,
                    "snippet": line.rstrip()[:120],
                })
    return hits


def cmd_tone(args):
    if args.files:
        files = [REPO_ROOT / f for f in args.files]
    else:
        files = in_scope_files()

    total = 0
    for f in files:
        is_readme = f.name == "README.md" and f.parent == REPO_ROOT
        hits = tone_check_file(f, is_readme=is_readme)
        if hits:
            rel = str(f.relative_to(REPO_ROOT))
            print(f"\n{rel} — {len(hits)} hit(s):")
            for h in hits:
                print(f"  line {h['line']:4d}  [{h['label']}]  {h['snippet']}")
            total += len(hits)

    if total == 0:
        print("No tone issues found.")
    else:
        print(f"\nTotal: {total} hit(s)")


# ---------------------------------------------------------------------------
# trace command
# ---------------------------------------------------------------------------

_REQ_ID_RE = re.compile(r'^(?:CR|FR|NFR|OR|CON)-\d+$')
_MD_FILENAME_RE = re.compile(r'\b([\w][\w.-]*\.md)\b')


def _req_sort_key(rid: str) -> tuple[str, int]:
    m = re.match(r'([A-Z]+)-(\d+)', rid)
    return (m.group(1), int(m.group(2))) if m else (rid, 0)


def _parse_met_by_tables(req_file: Path) -> dict[str, list[str]]:
    """Return {doc_basename: sorted [req_ids]} from 00-requirements.md.

    Uses 'Met by' column for FR/NFR/OR tables, 'Source' column for the
    Constraints table (Section 9), and 'Evidence' column for the Compliance
    table (Section 6, CR-NN rows).  Only counts .md files that exist in
    docs/architecture/.
    """
    arch_dir = req_file.parent
    text = req_file.read_text(encoding="utf-8")
    doc_reqs: dict[str, set[str]] = {}
    met_by_col: int | None = None
    source_col: int | None = None
    evidence_col: int | None = None

    for line in text.splitlines():
        if not line.startswith("|"):
            met_by_col = None
            source_col = None
            evidence_col = None
            continue

        raw_cells = line.split("|")
        cells = [c.strip() for c in raw_cells[1:-1]]  # drop leading/trailing empty

        # Skip separator rows
        if all(re.match(r"^-+$", c) for c in cells if c):
            continue

        # Detect header row
        if "Met by" in cells:
            met_by_col = cells.index("Met by")
            source_col = None
            evidence_col = None
            continue
        if "Source" in cells and "Met by" not in cells and "ID" in cells:
            source_col = cells.index("Source")
            met_by_col = None
            evidence_col = None
            continue
        if "Evidence" in cells and "Met by" not in cells and "Source" not in cells and "ID" in cells:
            evidence_col = cells.index("Evidence")
            met_by_col = None
            source_col = None
            continue

        # Data row
        active_col = met_by_col if met_by_col is not None else (source_col if source_col is not None else evidence_col)
        if active_col is None or not cells or active_col >= len(cells):
            continue

        req_id = cells[0]
        if not re.match(r"^(?:CR|FR|NFR|OR|CON)-\d+$", req_id):
            continue

        cell_text = cells[active_col]
        for md_m in _MD_FILENAME_RE.finditer(cell_text):
            basename = md_m.group(1)
            if (arch_dir / basename).exists():
                doc_reqs.setdefault(basename, set()).add(req_id)

    return {doc: sorted(ids, key=_req_sort_key) for doc, ids in doc_reqs.items()}


def _get_requirements_field(doc: Path) -> str:
    """Return the value after 'Requirements:' in the doc header, or '' if absent."""
    try:
        lines = doc.read_text(encoding="utf-8").splitlines()
    except Exception:
        return ""
    for line in lines[:10]:
        line = line.strip()
        if line.startswith("*") and line.endswith("*"):
            for part in line.strip("*").split("·"):  # · = U+00B7
                part = part.strip()
                if part.startswith("Requirements:"):
                    return part[len("Requirements:"):].strip()
    return ""


def _parse_req_field(raw: str) -> list[str]:
    """Split a Requirements field value into tokens."""
    if not raw or raw == "—" or raw == "-":
        return []
    return [t.strip() for t in raw.split(",") if t.strip()]


def cmd_trace(args):
    req_file = REPO_ROOT / ARCH_DIR / "00-requirements.md"
    if not req_file.exists():
        print(f"ERROR: {req_file} not found", file=sys.stderr)
        sys.exit(1)

    expected = _parse_met_by_tables(req_file)

    arch_docs = sorted((REPO_ROOT / ARCH_DIR).glob("*.md"))
    # 00-requirements.md is the source, not a target
    arch_docs = [d for d in arch_docs if d.name != "00-requirements.md" and d.name != "README.md"]

    errors: list[str] = []

    for doc in arch_docs:
        basename = doc.name
        exp_ids = expected.get(basename, [])
        raw = _get_requirements_field(doc)
        actual_tokens = _parse_req_field(raw)

        bad_fmt = [t for t in actual_tokens if not _REQ_ID_RE.match(t)]
        valid_actual = [t for t in actual_tokens if _REQ_ID_RE.match(t)]

        exp_set = set(exp_ids)
        act_set = set(valid_actual)
        missing = sorted(exp_set - act_set, key=_req_sort_key)
        extra = sorted(act_set - exp_set, key=_req_sort_key)

        # Order check: valid IDs should be in ascending sorted order
        correct_order = sorted(act_set, key=_req_sort_key)
        order_wrong = valid_actual != correct_order and not missing and not extra and not bad_fmt

        rel = str(doc.relative_to(REPO_ROOT))
        lines: list[str] = []
        if bad_fmt:
            lines.append(f"  bad-format IDs (not FR/NFR/OR/CON): {', '.join(bad_fmt)}")
        if missing:
            lines.append(f"  missing: {', '.join(missing)}")
        if extra:
            lines.append(f"  extra:   {', '.join(extra)}")
        if order_wrong:
            lines.append(f"  wrong order: got [{', '.join(valid_actual)}], want [{', '.join(correct_order)}]")
        if lines:
            errors.append(f"\n{rel}:")
            errors.extend(lines)

    if errors:
        print("Traceability errors:")
        for e in errors:
            print(e)
        sys.exit(1)
    else:
        print(f"Traceability OK ({len(arch_docs)} docs checked).")


# ---------------------------------------------------------------------------
# Entry point
# ---------------------------------------------------------------------------

def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = parser.add_subparsers(dest="command")

    p_facts = sub.add_parser("facts", help="Extract facts baseline")
    p_facts.add_argument("--out", metavar="FILE", help="Write JSON to FILE instead of stdout")

    p_diff = sub.add_parser("diff", help="Compare current facts to baseline")
    p_diff.add_argument("baseline", help="Path to baseline JSON")

    sub.add_parser("links", help="Check all relative links and anchors")

    p_tone = sub.add_parser("tone", help="Check for banned tone patterns")
    p_tone.add_argument("files", nargs="*", help="Specific files to check (default: all in-scope)")

    sub.add_parser("trace", help="Check Requirements: header fields against 00-requirements.md")

    args = parser.parse_args()

    os.chdir(REPO_ROOT)

    if args.command == "facts":
        cmd_facts(args)
    elif args.command == "diff":
        cmd_diff(args)
    elif args.command == "links":
        cmd_links(args)
    elif args.command == "tone":
        cmd_tone(args)
    elif args.command == "trace":
        cmd_trace(args)
    else:
        parser.print_help()
        sys.exit(1)


if __name__ == "__main__":
    main()

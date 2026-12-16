#!/usr/bin/env python3
"""
Prove that check_docs.py links exits non-zero when a broken relative link exists.

Places a temporary fixture inside docs/architecture/ (which is in-scope),
runs the link checker, asserts it fails, then removes the fixture.
"""

import subprocess
import sys
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[2]
FIXTURE = REPO_ROOT / "docs" / "architecture" / "_test_broken_link_fixture.md"
CHECK_DOCS = REPO_ROOT / "scripts" / "docs" / "check_docs.py"


def main() -> int:
    # Sanity: check_docs.py links must pass on clean repo before we add the fixture.
    result = subprocess.run(
        [sys.executable, str(CHECK_DOCS), "links"],
        capture_output=True, text=True,
    )
    if result.returncode != 0:
        print("FAIL: check_docs.py links already failing before fixture was added:", file=sys.stderr)
        print(result.stdout, file=sys.stderr)
        return 1

    # Add a fixture with a deliberately broken relative link.
    FIXTURE.write_text("[broken link](this-file-does-not-exist.md)\n")
    try:
        result = subprocess.run(
            [sys.executable, str(CHECK_DOCS), "links"],
            capture_output=True, text=True,
        )
        if result.returncode == 0:
            print("FAIL: check_docs.py links returned 0 — broken link was not detected", file=sys.stderr)
            return 1
        if "broken link" not in result.stdout:
            print("FAIL: expected 'broken link' in output, got:", file=sys.stderr)
            print(result.stdout, file=sys.stderr)
            return 1
        print("PASS: broken link correctly detected and rejected.")
        return 0
    finally:
        FIXTURE.unlink(missing_ok=True)


if __name__ == "__main__":
    sys.exit(main())

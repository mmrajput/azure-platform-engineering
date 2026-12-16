---
glob: "**"
---

# Runbook logging rule

When you help diagnose and fix a bug or infrastructure issue — anything that required
investigation before the solution was clear — remind the engineer to add a runbook entry
**before the PR is opened**.

Prompt to add an entry in `docs/runbook/<area>.md` using this template:

```markdown
## Issue: <short title>

**Work item:** AB#<id>
**Symptom:** what you saw
**Root cause:** why it happened
**Fix:** what resolved it (include the exact commands, file changes, or config values)
**Commits:** <sha>, <sha>
**Reproduced on:** <date>, <environment>
```

One entry per distinct root cause. If the same fix applies to multiple work items, list all
AB# references. Keep the fix section specific enough that someone reproducing from scratch
can follow it without reading the git diff.

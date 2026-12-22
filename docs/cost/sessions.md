# Session cost log

One row per engineer session that incurs Azure charges.

How to log:

1. Every story that creates or runs Azure resources has a child task "Log the session cost". Docs-only stories have none.
2. Add the row in the story's own PR, before the story closes. Azure can post costs a day late; if the figure is not there yet, write `not yet billed`.
3. Before each release, one PR replaces every `not yet billed` with the Cost Management figure. It is a task under the release feature.

| Date | Story | Description | Duration (h) | Cost (EUR) | Notes |
| --- | --- | --- | --- | --- | --- |
| 2026-12-21 | AB#31 | Bootstrap apply — state account + migration | not recorded | 0.01 | Account created 2026-12-21 in swedencentral (first try in westeurope failed, see ADR 0016); state migrated 2026-12-22. Cost is the Cost Management figure for `rg-shared-tfstate` read on 2026-12-22. |

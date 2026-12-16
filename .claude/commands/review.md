Run the three review agents on the current branch diff and summarize their findings.

Steps:
1. Get the diff against main: `git diff main...HEAD --name-only` to see changed files, then `git diff main...HEAD` for the full diff.
2. Run the three review agents in parallel, each reading the full diff and the relevant architecture docs:
   - **terraform-reviewer**: checks naming, tags, pinned versions, private endpoints, no public IPs, module test coverage. Reference: `docs/architecture/05-iac-terragrunt.md`, `07-testing.md`, `11-security.md`.
   - **k8s-reviewer**: checks resource limits, PodDisruptionBudgets, NetworkPolicy, non-root containers, images from ACR by digest. Reference: `docs/architecture/08-deployment-workflow.md`.
   - **security-reviewer**: checks for secrets, RBAC scope, Key Vault access patterns, checkov findings. Reference: `docs/architecture/11-security.md`, `22-threat-model.md`.
3. Each reviewer reports only gaps that affect correctness or a requirement in `docs/architecture/` or an ADR. Style preferences are optional.
4. Summarize findings in three sections (one per reviewer): **Blocking** (must fix before merge) and **Advisory** (worth noting). If a section is empty, say so explicitly.
5. If there are blocking findings, stop. Do not open a PR until they are resolved.

Note: this command reviews the diff only, not the whole repository.

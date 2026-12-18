# Runbook: MCP Setup

Known issues and fixes for the Azure DevOps MCP server (`@azure-devops/mcp`).

---

## MCP-01: azure-devops MCP crashes on startup with SyntaxError on `/v` regex flag

**Work item:** AB#3  
**Symptom:** MCP server fails to start; Claude Code shows the server as disconnected. The
terminal log contains a `SyntaxError` referencing the `/v` (unicodeSets) regex flag.  
**Root cause:** `@azure-devops/mcp` ≥ 2.x requires Node.js ≥ 20. The system Node (v18) does
not support the `/v` flag used by `string-width` (a transitive dependency via `yargs`). Two
separate resolution paths both need patching:

1. The `command` field in `.mcp.json` resolves `npx` from the shell `PATH` — which on a
   dev container or WSL2 machine typically points to the system Node 18.
2. Even when the absolute `npx` path is correct, the MCP package itself ships with
   `#!/usr/bin/env node` shebangs, so it re-resolves `node` from `PATH` at runtime and hits
   Node 18 again.

**Fix:**
1. Install Node 20 via nvm: `nvm install 20`
2. In `.mcp.json`, set `command` to the absolute npx binary:
   `/home/<user>/.nvm/versions/node/v20.20.2/bin/npx`
3. In `.mcp.json`, add an `env` entry that prepends the Node 20 bin dir to `PATH`:
   ```json
   "PATH": "/home/<user>/.nvm/versions/node/v20.20.2/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"
   ```
   Both steps are required. The absolute `npx` path alone is not enough because the
   shebang re-resolves `node` from `PATH`.

**Additional changes made at the same time:**
- Pinned `@azure-devops/mcp` to `2.11.1` (was `latest`) to prevent silent breakage on
  next install.
- Switched authentication to PAT via `--authentication pat`; renamed env var from
  `AZURE_DEVOPS_EXT_PAT` to `PERSONAL_ACCESS_TOKEN` (required by the 2.x package).
- The PAT must be base64-encoded and stored in `AZURE_DEVOPS_PAT_B64`; the package
  decodes it internally.
- ADO does not support project-scoped PATs; the token must be org-scoped.

**Commits:** `5e9fe16`, `cad319f`, `3ff9737`  
**Reproduced on:** 2026-12-16, WSL2 Ubuntu 22.04, system Node 18.x, nvm Node 20.20.2

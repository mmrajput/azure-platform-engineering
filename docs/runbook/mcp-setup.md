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
1. Make Node 20 or newer the default Node on the shell `PATH`, so both `npx` and the
   `node` in the package shebangs resolve to it: `nvm install 20 && nvm alias default 20`.
   Check with `node --version` and `which npx`.
2. In `.mcp.json`, set `"command": "npx"` and add no `PATH` entry under `env`.

   Do not hardcode an absolute npx path or a `PATH` override. The original fix did
   (`/home/<user>/.nvm/versions/node/v20.20.2/bin/npx`), and it was removed in `836218d`
   because that path does not exist on every machine. In the dev container, nvm lives
   under `/usr/local/share/nvm`. With Node 20+ first on `PATH`, one setting covers both
   resolution paths.

**Additional changes made at the same time:**
- Pinned `@azure-devops/mcp` to `2.11.1` (was `latest`) to prevent silent breakage on
  next install.
- Switched authentication to PAT via `--authentication pat`; renamed env var from
  `AZURE_DEVOPS_EXT_PAT` to `PERSONAL_ACCESS_TOKEN` (required by the 2.x package).
- The PAT must be base64-encoded and stored in `AZURE_DEVOPS_PAT_B64`; the package
  decodes it internally.
- ADO does not support project-scoped PATs; the token must be org-scoped.

**Commits:** `5e9fe16`, `cad319f`, `3ff9737`, `836218d`  
**Reproduced on:** 2026-12-16, WSL2 Ubuntu 22.04, system Node 18.x, nvm Node 20.20.2

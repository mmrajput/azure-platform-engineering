Pick the next story from the Azure DevOps backlog and prepare to implement it.

Steps:
1. Use the Azure DevOps MCP server to query the azure-platform project for User Stories in state New, ordered by priority then ID. Take the top one.
2. Show the engineer the story ID, title and acceptance criteria. Stop and wait for confirmation before proceeding.
3. After confirmation:
   a. Set the story to Active via MCP.
   b. Create a branch named `feature/AB<id>-<short-name>` where short-name is 2–4 words from the title, lowercase, hyphenated.
   c. Read `docs/architecture/README.md` and the architecture files it lists as relevant to this story's phase.
   d. Write a short plan (3–8 bullet points) covering: what files will be created or changed, which architecture docs are authoritative, and any open questions that need a decision before implementation starts.
4. Present the plan to the engineer. Wait for approval before writing any code.

Guardrails:
- Never start implementation without engineer approval of the plan.
- If the story has child tasks, list them and implement task by task, closing each when done.
- After every merge, verify the acceptance criteria against main before closing the story.

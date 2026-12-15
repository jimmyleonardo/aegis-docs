# AegisDocs User Guide

AegisDocs is the **source of truth** for your docs, tasks and AI agents. The same guide is available in-app under **Home → Guide**.

## Get started in 5 steps
1. **Fill your library**: click **New Note** (⌘N), or open the vault folder (⚙︎ on Home → *Show in Finder*) and drop `.md` files there. They are imported automatically.
2. **Choose an AI**: *Settings → AI Librarian*, then pick Claude/OpenAI (add an API key) or Ollama (local). Without AI, search and healing still work; only written answers do not.
3. **Press Heal now** on Home. This builds the search index and checks the library for broken links, duplicates and outdated docs.
4. **Connect Claude Code / Cursor**: click **Connect MCP** at the bottom left. Agents in your IDE can then read your docs and Work Items.
5. **Map a repo**: open **Architecture → Choose repo** to see which modules have no docs yet.

## Screens
| Screen | Purpose | Good to know |
|---|---|---|
| **Home** | Library health at a glance | *Review* = every fix waits for your approval; *Auto* = small, safe fixes are applied automatically. *Heal now* runs the checks (they also run every 10 minutes). |
| **Ask Library** | Ask questions about your docs | Answers come only from your docs, with clickable sources `[1] [2]`. *Save as doc* keeps a good answer as a new doc. |
| **Work Items** | Ideas, PRDs, bugs, tasks | Add *acceptance criteria* (testable conditions for done). *Draft criteria* / *Break into tasks* use AI. Drag cards Inbox → Spec'd → **Ready**; agents claim tasks from Ready. Without MCP: *Copy agent context*. |
| **Heal Queue** | Suggested fixes | Read the diff (red = removed, green = added), then *Apply* or *Dismiss*. Every change can be undone via version history. *Code drift* = the doc is older than its code. |
| **Architecture** | Repo map | Red "no docs" = undocumented; orange triangle = outdated docs; dashed red line = circular dependency. |
| **Databases** | Notion-style table / board | Change status in the Status column, or drag cards in Board mode. |
| **Insights** | Measure quality | *RAG Evals*: higher MRR = better search, then *Use best configuration*. *Usage*: AI calls and tokens. *Healing*: share of fixes you accepted. |

## Working with a team (no server needed)
Open ⚙︎ on Home → **Collaboration** and pick one:

**Git (recommended for developers)**
1. Create an empty **private** repo on GitHub or GitLab.
2. In AegisDocs choose *Git*, enter your name and paste the repo URL. AegisDocs turns the vault into a git repo and pushes it.
3. Teammates do the same with the same URL; they receive everything.
4. AegisDocs commits, pulls and pushes every minute (or click the sync button on Home).

It uses your existing git login (SSH key or credential helper). Full history of who changed what.

**Shared folder (easiest)**
1. Share a folder with your team in iCloud Drive (*Share Folder*), Dropbox or Google Drive.
2. In AegisDocs choose *Shared folder* → *Choose shared folder…* and pick it. Everyone does the same.

**What happens when two people edit the same doc?** Nobody is overwritten. Your version stays, and the other version shows up in the **Heal Queue** as *Sync conflict* with a diff: *Apply* switches to theirs, *Dismiss* keeps yours.

**Deletions** sync too. As a safety brake, if most files suddenly disappear (e.g. the shared folder is offline), AegisDocs skips the deletions and tells you.

## Privacy (⚙︎ on Home)
- **Local-only**: nothing is sent to hosted AI (Apple embeddings + Ollama).
- **Redact secrets**: API keys, tokens, passwords and emails are redacted before anything is sent to hosted AI.

## Working with Claude Code
1. Create a Work Item (in the app, or ask the agent: *"create an aegisdocs work item: bug …"*).
2. Complete the acceptance criteria and move it to **Ready**.
3. In Claude Code:
   > Use aegisdocs: call `next_task` for my repo, then `get_task_context`. Implement it with tests, run the build, then `report_progress` with status review and any lesson learned.
4. Check the result in **Work Items** (status *In Review*, agent log, test results), then review the PR.
5. If a doc became outdated, the agent calls `report_outdated` and the doc appears in the **Heal Queue**.

## FAQ
- **My library is empty / everything shows 0?** Add docs first (step 1), then press *Heal now*.
- **Ask Library doesn't write answers?** Choose an AI provider (step 2). Without one, it shows the most relevant passages instead.
- **Are automatic fixes safe?** *Review* mode changes nothing without your approval, and every change can be undone.
- **Where are my files?** ⚙︎ on Home → *Markdown vault → Show in Finder*.
- **Can my team use it?** Yes, without a server: see *Working with a team* above.

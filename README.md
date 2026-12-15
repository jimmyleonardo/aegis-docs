# AegisDocs

> **The knowledge layer for developers and AI agents.** A native macOS source of truth that stays accurate against your code, heals itself, and serves grounded context to coding agents over MCP.
> Built with SwiftUI, Swift Charts, NaturalLanguage, WKWebView and the Model Context Protocol. Created by **Jimmy Leonardo**.

![macOS 14+](https://img.shields.io/badge/macOS-14.0%2B-blue)
![Swift 6](https://img.shields.io/badge/Swift-6.0-orange)
![MCP Ready](https://img.shields.io/badge/MCP-49%20Tools-purple)
![Tests](https://img.shields.io/badge/tests-51%20passing-green)
![License: MIT](https://img.shields.io/badge/License-MIT-green)

![AegisDocs Main Interface](docs/screenshots/aegisdocs-main.png)

---

> 📘 **New here?** Read the [User Guide](docs/USER_GUIDE.md), also available in-app under **Home → Guide**.

## Case study

### The problem
Docs rot. Code changes every day, but the pages that explain it do not, and AI coding agents make it worse: they confidently follow outdated docs, or they get no project context at all and guess. Team knowledge ends up scattered across notes, wikis, tickets and chat.

### The approach
AegisDocs treats documentation as a **living system** with one job: to be the source of truth that humans and agents both read from.

```text
 Idea / PRD / Bug ──► Work Items ──┐                         ┌──► Claude Code / Cursor / any MCP agent
 Notes, snippets, repo Markdown ───┼──► Knowledge layer ──MCP┤     (semantic_search, get_task_context,
 Repository source code ───────────┘    (Markdown vault)     │      next_task, report_progress, report_outdated)
                                         │      ▲            └──► Ask Library (RAG chat with citations)
                         ┌───────────────┘      │
                         ▼                      │
        Retrieval pipeline                Self-healing engine
        chunk → embed → BM25 + vector     broken links · unlinked mentions · learned links
        → graph expansion → rerank        duplicates · stale pages · CODE DRIFT
                         │                      │
                         └──► Evals & telemetry ◄┘   (MRR / recall@k, LLM-as-judge, latency, tokens, acceptance)
```

### Key design decisions & trade-offs
| Decision | Why | Trade-off |
|---|---|---|
| **Markdown vault** with YAML frontmatter as the storage contract | Portable (Obsidian, git, any editor); no lock-in | Two-way sync needs conflict rules: a file only wins when it is *newer* than the stored doc |
| **Hybrid retrieval** (BM25 + embeddings) with a **local reranker** | Keyword search wins on exact API names, vectors on paraphrases; reranking fixes ordering cheaply | More moving parts, so every stage is measured by the eval harness |
| **Selectable embeddings**: on-device (Apple), Ollama, OpenAI, Voyage | Free and private by default; higher quality when allowed | Index is rebuilt when the provider changes (unchanged chunks are reused via content hashes) |
| **Contextual chunks** (doc title + summary + section prepended) | Chunks stay meaningful out of context | Slightly larger embedding inputs |
| **Auto vs Review healing** with **adaptive thresholds** | Safe fixes happen without you; your dismissals raise the bar per fix type | Content rewrites always wait for a human |
| **Serverless collaboration** (git or shared folder over the Markdown vault) | No backend to run or pay for; git gives history and review | Not real-time; concurrent edits to the same doc are resolved by review instead of live merging |
| **Guardrails** before any hosted call | Secrets/PII redaction and a local-only switch | Redaction can hide a value the model needed |
| **Knowledge layer, not an agent runner** | AegisDocs owns *what & why* (spec, context, lessons); agents own *doing* (code, test, build) | Execution lives in the IDE/agent of your choice |

### Results (built-in eval set, on-device embeddings)
Reproducible: 12-doc corpus, 24 paraphrased questions, `swift test` (CI publishes this table on every push).

| Retrieval configuration | Hit@1 | Recall@5 | MRR |
|---|---|---|---|
| Keyword (BM25) | 0.71 | 0.92 | 0.799 |
| Vector | 0.46 | 0.71 | 0.547 |
| Vector + contextual chunks | 0.50 | 0.75 | 0.596 |
| Hybrid + contextual | 0.71 | 0.92 | 0.799 |
| **Hybrid + local rerank + contextual** | **0.75** | **0.92** | **0.819** |
| Hybrid + rerank + graph expansion + contextual | 0.75 | 0.92 | 0.819 |

What this shows: contextual chunks improve vector MRR by **+9%** (0.547 → 0.596); on-device sentence embeddings alone are weak on short technical text, so hybrid retrieval with a reranker is the safe default. Hosted embeddings (Voyage/OpenAI) and the Voyage reranker can be compared in-app under **Insights → RAG Evals**, together with **LLM-as-judge** faithfulness and citation accuracy.

### What I learned
- Measure before tuning: intuition said "vectors beat keywords"; the evals said otherwise for this corpus.
- Self-healing needs a human feedback loop, otherwise automation erodes trust. Acceptance rates per fix type now drive auto-apply thresholds.
- The most dangerous bugs are in sync code: a failed read once could overwrite the whole library with an empty one. That path now backs up and blocks saving.

---

## Features

### Knowledge OS
- **Home**: health score, code-drift count, RAG index status, items needing attention, open tasks and self-healing activity.
- **Markdown vault**: every doc is mirrored as `.md` with frontmatter (`aegis_id`, `status`, `tags`…). Edit in Obsidian or any editor; edits and new files are imported back. A stale file never overwrites newer edits.
- **Ask Library (RAG)**: contextual heading-level chunks over docs, snippets, linked repo Markdown and (optionally) **source code** split by declarations. Hybrid BM25 + vector search, wiki-link **graph expansion**, **local or Voyage reranking**. Answers always cite sources and can be saved as new docs.
- **Self-healing (Auto or Review)**: broken `[[links]]`, unlinked mentions, learned related links, duplicates (merge without deleting), stale pages and **code drift** with AI rewrites shown as diffs. Every fix goes through version history.
- **Work Items**: Ideas, PRDs, Bugs and Tasks with acceptance criteria on a pipeline board (Inbox → Spec'd → Ready → Running → In Review → Done). AI drafts acceptance criteria, splits PRDs into tasks, and builds an **agent context pack** (spec + relevant knowledge + lessons + outdated-doc warnings). Agents claim Ready work and report progress and lessons through MCP.
- **Insights**: **RAG Evals** (Hit@1, Recall@5, MRR, latency per configuration, misses, LLM-as-judge, "use best configuration"), **Usage** (searches with p50/p95 latency, LLM calls, estimated tokens, agent tool calls per day) and **Healing** (acceptance per fix type, adaptive auto-apply thresholds).
- **Team collaboration without a server**: share the vault via **git** (AegisDocs commits, merges and pushes; GitHub/GitLab only stores it) or a **shared folder** (iCloud Drive, Dropbox, Google Drive). Concurrent edits never overwrite anyone: your version stays and theirs becomes a reviewable *Sync conflict* diff. Deletions sync with a mass-deletion safety brake.
- **Guardrails**: secret/PII redaction before hosted calls (API keys, tokens, private keys, passwords, emails) and a **local-only** mode.
- **Databases**: Notion-style Table and Board views over docs and tasks.
- **Architecture**: Archify-style living map of any repo (modules, dependencies, cycles, hotspots) linked to docs, with drift markers, coverage, module docs, latest-commit walkthroughs and interactive HTML export.

### Documentation & Tutorial Browser
- **2-Pane Dash-Style Interface** with toggleable left panel (`⌘\`) for full-width distraction-free reading.
- **Instant Fuzzy Search (`⌘K`)** across local docs, snippets, courses, and local project files, plus **1-click Online Tutorial Search** (Apple Developer, Android Developers, Kotlin Docs, MDN, Hacking with Swift, Medium, Dev.to, YouTube, DuckDuckGo).
- **13+ Curated Documentation Packs** — Download or remove entire packs anytime from **Manage Docs**.
- **Built-in Multi-Tab WebView** (`⌘T` / `⌘W`) with **Reader Mode**, **Offline `.webarchive` saving**, **Auto-Title** URL fetcher, and 1-click **Add to Course** from any web/Medium article.
- **Local Project Docs Folders** — Link local directories containing `.md`, `.yaml`, `.yml`, `.json`, or `.txt` files (e.g., repository docs or OpenAPI specs generated by AegisCeptor) to browse in-app and query via MCP.
- **Cache Manager** — View exact offline cache size and clear all WebView + `.webarchive` cache in 1 click.

### Step-by-Step Learning Hub
- **Structured Learning Paths** — Organize study materials into ordered lessons with progress bars, step reordering (`Move Up` / `Move Down`), inline editing, and single-course export (`.md` or `.json`).
- **Interactive `Run Code ▶` Playground** — Available in a standalone **Playground** tab, inside every **Lesson**, and inside **Code Snippets**:
  - **JavaScript**: Runs natively via macOS built-in **`JavaScriptCore`** (zero Node.js required!) or Node.js if installed.
  - **Bash / Zsh**: Built into every macOS installation.
  - **Swift & Python 3**: Uses local runtimes with safe `xcode-select` detection (never triggers surprise macOS shim errors) and a 10-second timeout sandbox.
  - **Zero-Install Online Fallback**: For languages without a local runtime (e.g., Kotlin, Go, Rust, or Swift/Python on a fresh Mac), 1-click **`Run Online`** copies your code and opens the official online playground inside an AegisDocs tab.
- **Self-Check Quizzes** — Multiple-choice knowledge checks with instant feedback and explanations (auto-generated by AI via MCP or added manually).
- **My Notes & Needs Review** — Capture takeaways in your own words and flag confusing steps; AI agents can read your `Needs Review` queue via MCP (`get_needs_review`) and re-explain topics simply.
- **Learning Dashboard** — Overview of courses, completed steps, `Continue Learning`, `Needs Review` queue, and clickable Tag Explorer.

### Sync, Shortcuts & Menu Bar
- **1-Click iCloud Drive Sync** — Syncs `library.json`, `learning_paths.json`, and `offline_archives/` via `iCloud Drive/AegisDocs` across all your Macs (shared automatically with `aegisdocs-mcp`).
- **Global Hotkey (`⌘⇧D`)** — Summon AegisDocs and focus Search from any application on macOS.
- **Menu Bar Quick Launcher** — Instant search and 1-click snippet copy from the macOS menu bar.

---

## Installation

### Option 1: Install from DMG
1. Open `dist/AegisDocs.dmg`.
2. Drag **AegisDocs.app** into **Applications**.
3. Launch **AegisDocs** from Spotlight or `/Applications/AegisDocs.app`.

### Option 2: Build & Install from Source
Requires macOS 14+ and Xcode / Swift 6 toolchain:

```bash
git clone <your-repo-url>
cd Documentation
./scripts/package_dmg.sh
open /Applications/AegisDocs.app
```

For quick development builds without DMG packaging:

```bash
./scripts/build_app.sh
open dist/AegisDocs.app
```

---

## Connecting MCP (`aegisdocs-mcp`)

### 1-Click Connect (Recommended)
1. Click the **`MCP`** button in the AegisDocs toolbar.
2. Click **`Connect`** next to your AI client (**Antigravity**, **Claude Code CLI**, **Claude Desktop**, **Gemini CLI**, **Cursor**, or **Windsurf**) — or click **`Connect All Detected`**.
3. Restart your AI client to load the `aegisdocs` MCP tools.

To disconnect at any time, click **`Remove`** in the same window.

### Manual JSON Configuration
```json
{
  "mcpServers": {
    "aegisdocs": {
      "command": "/Applications/AegisDocs.app/Contents/MacOS/aegisdocs-mcp",
      "args": []
    }
  }
}
```

### Available MCP Tools (49, highlights)

| Tool | Purpose |
|---|---|
| `search_knowledge` | Unified ranked full-text search across docs, snippets, courses & local project files |
| `get_doc` | Retrieve full code, Markdown notes, tags & URL for a doc item |
| `fetch_doc_page` | Read clean text/code from a doc's offline `.webarchive` cache or live URL |
| `list_local_folders` | List linked local project documentation folders |
| `search_local_docs` | Search Markdown / OpenAPI / YAML / JSON files in linked local folders |
| `read_local_doc` | Read full contents of a file inside a linked local folder |
| `create_learning_path` | Create a new step-by-step course folder with lessons, code, exercises & quizzes |
| `add_lesson` | Append a new lesson step (with optional quiz) to an existing course |
| `list_learning_paths` | List all learning paths and completion progress |
| `get_learning_path` | Read all lesson content for a specific course |
| `mark_lesson_completed` | Mark a lesson step as completed or incomplete |
| `get_needs_review` | Return all lessons flagged as `Needs Review` along with the learner's notes |
| `delete_learning_path` | Delete a learning path folder |
| `list_docs` | List or filter saved documentation URLs, snippets & cheat sheets |
| `add_doc_item` | Save a new tutorial URL, code snippet, or cheat sheet |
| `delete_doc_item` | Delete a documentation item by ID |
| `semantic_search` | RAG passages (contextual chunks) with source titles to cite |
| `get_heal_queue` | Pending self-healing issues: drift, broken links, duplicates, stale pages |
| `report_outdated` | Report a doc your change made outdated (optionally with a rewrite) → Heal Queue |
| `create_work_item` | Capture an idea, PRD, bug or task from the IDE, with acceptance criteria |
| `list_work_items` | List work items by status, type or repo |
| `next_task` | Claim the most urgent Ready task/bug (marks it Running) |
| `get_task_context` | Spec + acceptance criteria + relevant knowledge + lessons + outdated-doc warnings |
| `report_progress` | Log progress, test results and status; lessons are saved to the knowledge base |

### Example Prompts
- **Generate a course:**
  > *"Use aegisdocs MCP to create a 6-step beginner course 'SwiftUI from Zero to First App' with runnable Swift examples, practice exercises, and 2 quiz questions per step."*
- **Review confusing topics:**
  > *"Call `get_needs_review` on aegisdocs and explain each flagged concept again using simpler analogies."*
- **Agent work loop (Claude Code):**
  > *"Use aegisdocs: call `next_task` for repo aegis-docs, then `get_task_context`. Implement it with tests, run the build, and `report_progress` with status review and any lesson learned. If a doc became outdated, call `report_outdated`."*
- **Capture a bug from the IDE:**
  > *"Create an aegisdocs work item: bug 'Search crashes on empty query', P1, with acceptance criteria."*
- **Query docs during coding / AegisCeptor analysis:**
  > *"Search aegisdocs knowledge for our OpenAPI auth flow and Swift URLSession pattern."*

---

## Keyboard Shortcuts

| Shortcut | Action |
|---|---|
| `⌘⇧D` | Global shortcut — bring AegisDocs to front & focus Search |
| `⌘K` | Focus Search (opens left panel automatically if hidden) |
| `⌘\` | Hide / Show Left Panel (full-width reading mode) |
| `⌘N` | Add new URL Bookmark, Code Snippet, or Cheat Sheet |
| `⌘T` | Open a new Web Tab |
| `⌘W` | Close active Tab |
| `⌘R` | Run Code (in Playground) |
| `⌘?` | Open AegisDocs Help & About |
| `⌘⇧E` / `⌘⇧I` | Export / Import JSON Backup |

---

## Code Signing & Apple Notarization

`scripts/package_dmg.sh` automatically detects your **Developer ID Application** certificate, signs both `AegisDocs.app` and `aegisdocs-mcp` with Hardened Runtime (`--options runtime --timestamp`), packages `dist/AegisDocs.dmg`, and optionally submits it to Apple Notarization.

1. Store your `notarytool` credentials once in Keychain (or reuse your existing AegisCeptor profile):
   ```bash
   xcrun notarytool store-credentials "aegis-notary" \
     --apple-id "YOUR_APPLE_ID" \
     --team-id "YOUR_TEAM_ID" \
     --password "YOUR_APP_SPECIFIC_PASSWORD"
   ```
2. Build, sign, notarize, staple, and install:
   ```bash
   NOTARY_PROFILE="aegis-notary" ./scripts/package_dmg.sh
   ```

---

## Project Architecture

```text
├── Package.swift                      # SwiftPM manifest (AegisDocs + aegisdocs-mcp)
├── LICENSE                            # MIT License
├── README.md
├── scripts/
│   ├── generate_icon.swift            # Programmatic 1024px macOS AppIcon generator
│   ├── build_app.sh                   # Release build + .app bundle + AppIcon.icns
│   └── package_dmg.sh                 # Developer ID signing + DMG + Apple Notarization
├── PLANNING.md                        # Roadmap & status
├── .github/workflows/ci.yml           # Build + tests + eval summary on every push
├── Tests/AegisDocsTests/              # 36 unit tests incl. the retrieval eval
└── Sources/
    ├── AegisDocs/
    │   ├── AegisDocsApp.swift         # App lifecycle, MenuBarExtra & menu commands
    │   ├── Models/
    │   │   ├── DocItem.swift          # DocItem, LocalDocFolder, WorkspaceTab
    │   │   └── LearningPath.swift     # LearningPath, Lesson, QuizQuestion
    │   ├── Services/
    │   │   ├── KnowledgeOS/
    │   │   │   ├── KnowledgeOSService.swift      # Coordinator: vault, index, heal queue, Ask Library, scheduler
    │   │   │   ├── KnowledgeOS+Engineering.swift # LLM gateway, telemetry, evals, adaptive healing, work items
    │   │   │   ├── MarkdownVault.swift           # Markdown/frontmatter mirror + wikilink helpers
    │   │   │   ├── KnowledgeIndex.swift          # Chunking (docs + code), embeddings, index build
    │   │   │   ├── RetrievalPipeline.swift       # BM25 + vector, graph expansion, local/Voyage rerank
    │   │   │   ├── HealEngine.swift              # Issue detection + safe application
    │   │   │   ├── EvalHarness.swift             # Datasets, Hit@1 / Recall@5 / MRR, built-in sample
    │   │   │   ├── WorkItems.swift               # Idea / PRD / Bug / Task model + vault export
    │   │   │   ├── Guardrails.swift              # Secret & PII redaction
    │   │   │   └── Telemetry.swift               # JSON Lines event log shared with the MCP server
    │   │   ├── CodeRunnerService.swift # Native JavaScriptCore + safe local/online runner
    │   │   ├── FuzzyMatcher.swift     # Scored fuzzy search engine
    │   │   ├── GlobalHotKeyManager.swift # Carbon global hotkey (⌘⇧D)
    │   │   ├── MCPClientManager.swift # 1-click MCP Connect/Remove for AI clients
    │   │   └── SyntaxHighlighter.swift # Native multi-language syntax highlighter
    │   ├── Store/
    │   │   ├── DocStore.swift         # JSON persistence, iCloud Sync & live file watcher
    │   │   ├── DocsetCatalog.swift    # 13+ curated doc packs & online search engines
    │   │   └── StarterLibrary.swift   # Reference starter definitions
    │   └── Views/
    │       ├── MainWorkspaceView.swift
    │       ├── LearningDashboardView.swift
    │       ├── LearningPathView.swift
    │       ├── LearningPathEditorSheet.swift
    │       ├── PlaygroundView.swift
    │       ├── WebBrowserView.swift
    │       ├── SnippetDetailView.swift
    │       ├── LocalDocReaderView.swift
    │       ├── DocsetCatalogSheet.swift
    │       ├── MCPSetupSheet.swift
    │       ├── HelpAboutSheet.swift
    │       ├── ItemEditorSheet.swift
    │       ├── QuickSearchSheet.swift
    │       └── MenuBarQuickLauncher.swift
    └── AegisDocsMCP/
        └── main.swift                 # Standalone stdio JSON-RPC 2.0 MCP server
```

---

## Data Storage

- **Local default:** `~/Library/Application Support/AegisDocs/`
- **With iCloud Drive Sync enabled:** `~/Library/Mobile Documents/com~apple~CloudDocs/AegisDocs/`
- **Override (tests/CI, MCP server):** set `AEGISDOCS_DATA_DIR=/path/to/dir`

Knowledge OS files in that folder: `Vault/` (Markdown mirror), `knowledge_index.json` (+ vector-free `knowledge_chunks.json` for MCP), `heal_queue.json`, `work_items.json`, `telemetry.jsonl`, `eval_runs.json`, `eval_dataset.json`, `knowledge_activity.json`.

## Development

```bash
swift build          # app + MCP server
swift test           # 51 tests, prints the retrieval eval table
./scripts/package_dmg.sh   # signed + notarized DMG
```

---

## License

Released under the [MIT License](LICENSE).
Copyright © 2026 **Jimmy Leonardo**.

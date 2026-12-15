# AegisDocs Planning

> **Positioning:** AegisDocs is the *knowledge layer* for developers and AI agents: a source of truth that stays accurate against the code, heals itself, and serves grounded context over MCP.
>
> **Scope test for every feature:** does it make knowledge more *accurate*, more *findable*, or more *useful to agents*? If not, it belongs in a separate tool (for example an agent runner) that talks to AegisDocs over MCP.

_Last updated: 2026-12-15_

---

## Status overview

| Area | Status | Notes |
|---|---|---|
| Knowledge OS shell (Home, 3-pane layout, sidebar) | ✅ Done | Home dashboard, health score, activity |
| Markdown vault (two-way, Obsidian-compatible) | ✅ Done | Newer-file-wins import; rename tracking |
| RAG index + Ask Library | ✅ Done | Contextual chunks, citations, save answer as doc |
| Embedding providers | ✅ Done | On-device, Ollama, OpenAI, Voyage |
| Retrieval pipeline | ✅ Done | BM25 + vector hybrid, graph expansion, local/Voyage rerank |
| Code indexing | ✅ Done | Declaration-level chunks from repos mapped in Architecture (opt-in) |
| Self-healing (Auto / Review) | ✅ Done | Links, mentions, learned links, duplicates, stale, code drift + AI rewrite |
| Adaptive healing thresholds | ✅ Done | Acceptance rate per fix type drives auto-apply |
| Databases (Table / Board) | ✅ Done | Docs + tasks |
| Architecture map (Archify-style) | ✅ Done | Coverage, drift markers, commit walkthrough, HTML export |
| Work Items (Idea / PRD / Bug / Task) | ✅ Done | Pipeline board, AI criteria + breakdown, agent context pack |
| MCP for agents | ✅ Done | 49 tools incl. `semantic_search`, `next_task`, `get_task_context`, `report_progress`, `report_outdated` |
| RAG evals | ✅ Done | Hit@1, Recall@5, MRR, latency, misses; built-in reproducible set; LLM-as-judge |
| Observability | ✅ Done | `telemetry.jsonl` shared by app + MCP; Insights → Usage |
| Guardrails | ✅ Done | Secret/PII redaction, local-only mode |
| Tests + CI | ✅ Done | 51 tests; GitHub Actions publishes the eval table |
| Folders | ✅ Done | Nested sub-folders, rename, drag & drop; mirrored as directories |
| Team collaboration (serverless) | ✅ Done | Git sync (commit/merge/push, conflicts → Heal Queue) or shared folder; deletion sync with safety brake |
| Data-safety fix | ✅ Done | Unreadable `library.json` is backed up, never overwritten |

---

## Milestones

### M1: Knowledge layer foundation ✅
Vault, RAG index, Ask Library, heal engine, databases, architecture map, MCP knowledge tools.

### M2: AI engineering rigor ✅
- Eval harness + built-in dataset + LLM-as-judge
- Hybrid retrieval, contextual chunks, reranking, graph expansion, code index
- Telemetry + Insights, guardrails, adaptive healing
- Work Items + agent MCP loop (`next_task` → `get_task_context` → `report_progress`)
- CI

### M3: Quality & depth (next)
- [ ] Bigger eval set from a real library (≥100 questions; AI-generated + hand-checked)
- [ ] Compare hosted embeddings (Voyage `voyage-3`, OpenAI) vs on-device in the README results table
- [ ] Persist query embeddings in a small cache to cut search latency
- [ ] Incremental index updates on save (currently on the 10-minute tick / manual)
- [ ] Chunk-level citations in the editor (jump to the exact heading)
- [ ] Drift detection per symbol (function signature changed) instead of per file
- [ ] Share Work Items between teammates (currently each machine keeps its own; docs are shared)
- [ ] Show "last edited by" per doc from git history
- [ ] Real token usage from provider responses instead of estimates; cost per provider

### M4: Portfolio polish (next)
- [ ] Fresh screenshots of Home, Ask Library, Heal Queue, Work Items, Insights
- [ ] 2–3 minute demo video: code change → drift detected → AI rewrite → agent uses corrected docs via MCP
- [ ] Blog post 1: "Measuring RAG for developer docs: why keywords beat vectors (until they don't)"
- [ ] Blog post 2: "Docs that heal themselves: a human-in-the-loop design"
- [ ] Architecture diagram image for the README

### Separate project: Agent Runner (not part of AegisDocs)
A small CLI / menu-bar tool that:
1. calls `next_task` on AegisDocs MCP,
2. creates a git worktree per task and runs a headless agent (e.g. `claude -p` or the Claude Agent SDK) with `get_task_context`,
3. loops *write tests → implement → test → build → fix* with retry and budget limits,
4. opens a PR and calls `report_progress` (+ lessons, + `report_outdated`).

Human gates stay at **approve spec** and **approve merge**; low-risk task types may auto-merge later.

---

## Architecture notes

- **Storage contract:** Markdown + YAML frontmatter in the vault; JSON side files (`heal_queue.json`, `work_items.json`, `telemetry.jsonl`, `knowledge_chunks.json`) are the shared interface between the app and the MCP server.
- **Concurrency rule:** the app reloads a side file when its modification date changes, so MCP writes are picked up without a server process.
- **Safety rules:** never overwrite a file that failed to load; a vault file only wins when newer than the doc; merges never delete; every automated edit goes through version history; hosted calls pass through guardrails.

## Known limitations
- On-device sentence embeddings are English-centric; mixed Indonesian/English libraries do better with Voyage or OpenAI embeddings.
- `knowledge_chunks.json` search in the MCP server is keyword-only (no query embedding without the app).
- Smoke tests from a terminal cannot read iCloud Drive files (macOS privacy). Use `AEGISDOCS_DATA_DIR` for isolated testing.

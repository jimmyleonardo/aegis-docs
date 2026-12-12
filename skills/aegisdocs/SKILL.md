---
name: aegisdocs
description: Use AegisDocs MCP as a shared Obsidian-style Knowledge Graph, Blueprint Explainer, and Spatial Architecture Canvas across coding sessions. Automatically query build context before coding, record session learnings, draw architecture diagrams on Spatial Canvas, and highlight PR impact.
---

# AegisDocs Agent Skill

When working in a repository with **AegisDocs MCP** (`aegisdocs-mcp`) connected, follow this workflow to keep engineering knowledge compounding and visually mapped:

## 1. Before Implementing a Feature
- Call `get_build_context` with the feature topic or keywords to pull relevant Markdown docs, snippets, Mermaid diagrams, and cross-linked decisions.
- Check `list_blueprints` / `get_blueprint` to see if an active Project Blueprint already defines the goal, checklist, and support docs.
- Pay attention to any `[OUTDATED / SUPERSEDED]` warnings returned by `get_build_context`.

## 2. After Solving a Non-Trivial Bug or Architecture Task
- Call `record_session_learning` with `title`, `problem`, `rootCause`, `solution`, `code`, `folderName`, and `linkTo` so future sessions inherit the lesson automatically.
- Use `publish_finding` with `supersedes` if a new decision replaces an older doc.

## 3. Visual Architecture & PR Walkthroughs
- Whenever explaining a multi-component system or data flow, call `upsert_canvas_diagram` with `nodes`, `edges`, and `storySteps` so the user gets an interactive **Spatial Canvas** board with **Guided Story Walkthrough** and 1-click **Export Interactive HTML**.
- When preparing or reviewing a PR, call `highlight_pr_impact` with `prTitle` and `changedTerms` to map directly touched docs and downstream blast radius onto a dedicated PR Impact Canvas board.

## 4. Markdown Best Practices inside AegisDocs
- Connect related notes with `[[WikiLinks]]` and inline `#tags`.
- Embed architecture diagrams using fenced ` ```mermaid ` code blocks (`graph LR`, `sequenceDiagram`, `stateDiagram-v2`).
- Use `> [!NOTE]`, `> [!TIP]`, `> [!WARNING]`, and `> [!CAUTION]` callouts for key architectural decisions.

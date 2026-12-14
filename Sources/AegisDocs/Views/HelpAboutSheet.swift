import SwiftUI

struct HelpAboutSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var selectedTab: HelpTab = .quickStart

    enum HelpTab: String, CaseIterable, Identifiable {
        case quickStart = "Quick Start"
        case features = "Features & Tools"
        case livingMCP = "Living Library & MCP"
        case shortcuts = "Shortcuts"

        var id: String { rawValue }
    }

    private var accent: Color { AegisThemeManager.shared.accentColor }

    private var appVersion: String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "1.2.1"
    }

    var body: some View {
        VStack(spacing: 0) {
            // Header / About Banner
            HStack(spacing: 16) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 58, height: 58)

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 8) {
                        Text("AegisDocs")
                            .font(.title2.bold())
                        Text("v\(appVersion)")
                            .font(.caption.monospaced().weight(.semibold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(accent.opacity(0.16))
                            .foregroundStyle(accent)
                            .clipShape(Capsule())
                    }
                    Text("Living Knowledge Library, Tasks & Calendar, 4-Mode Graph, AI Librarian & 41-Tool MCP Hub")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Text("Created by **Jimmy Leonardo** · MIT Open Source")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }

                Spacer()

                Button("Close") { dismiss() }
                    .buttonStyle(AegisPrimaryButtonStyle())
                    .keyboardShortcut(.cancelAction)
            }
            .padding(18)
            .background(.bar)

            // Unified 34pt Tab Bar
            HStack(spacing: 8) {
                ForEach(HelpTab.allCases) { tab in
                    AegisFilterPillButton(
                        title: tab.rawValue,
                        isSelected: selectedTab == tab
                    ) {
                        selectedTab = tab
                    }
                }
                Spacer()
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
            .background(Color(nsColor: .windowBackgroundColor))

            Divider().opacity(0.5)

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    switch selectedTab {
                    case .quickStart:
                        quickStartContent
                    case .features:
                        featuresTabContent
                    case .livingMCP:
                        livingMCPTabContent
                    case .shortcuts:
                        shortcutsTabContent
                    }
                }
                .padding(22)
            }
        }
        .frame(width: 780, height: 660)
    }

    // MARK: - Tab 1: Easy 5-Step Quick Start

    @ViewBuilder
    private var quickStartContent: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("How AegisDocs Works (5-Minute Guide)")
                    .font(.title3.bold())
                Text("Think of AegisDocs as a Living Source of Truth where your notes, diagrams, code snippets, and AI agents continuously learn from each other.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            quickStepRow(
                number: 1,
                icon: "square.and.pencil",
                color: accent,
                title: "Capture, Dictate & Link Knowledge (⌘N)",
                detail: "Press **⌘N** to create a Markdown note. Type **`[[`** to link another doc, **`/`** for Slash Commands (`/mermaid`, `/callout`, `/table`), or click the **Mic** icon for on-device Voice Dictation. Click **Pin Code** to track Git freshness."
            )

            quickStepRow(
                number: 2,
                icon: "calendar",
                color: .red,
                title: "Tasks, Meetings & Apple Calendar Sync",
                detail: "Open **Tasks & Calendar** in the sidebar. Create a Task or Meeting, attach any doc via **Link Doc**, and click **Sync Calendar** to push it straight into macOS Apple Calendar — or click **Import Calendar** to pull upcoming 14 days of events."
            )

            quickStepRow(
                number: 3,
                icon: "point.3.connected.trianglepath.dotted",
                color: Color(red: 0.16, green: 0.78, blue: 0.62),
                title: "Explore in 4-Mode Graph (⌘G) & AI Librarian",
                detail: "Switch Graph between **Cards**, **Atlas**, **Orbital**, and **Layered** to trace **Upstream / Downstream / Route**. Click **AI (`sparkles`)** in the top-right toolbar to chat with your entire Library offline for free (0 setup via Apple NaturalLanguage)."
            )

            quickStepRow(
                number: 4,
                icon: "brain.head.profile",
                color: .blue,
                title: "Keep Your Library Alive (Settings ⌘,)",
                detail: "Press **⌘,** (gear icon) to open **Settings**: customize Theme & Modules, configure **Live Sync Center** (iCloud / Google Drive / Online Docs / Snippets), schedule **Auto-Pilot Orbs**, or open **Living Library Hub** (Health Radar, Synthesis, Blackboard & Flashcards)."
            )

            quickStepRow(
                number: 5,
                icon: "antenna.radiowaves.left.and.right",
                color: .green,
                title: "Connect Your AI & MCP Agents (41 Tools)",
                detail: "Click **Connect MCP** in the bottom-left sidebar to link Antigravity, Claude, Cursor, or Codex. Your AI agents share the exact same cloud folder, read context (`get_build_context`), create tasks/meetings, draw Canvas diagrams, and post findings live."
            )
        }
    }

    // MARK: - Tab 2: Complete Features & Tools

    @ViewBuilder
    private var featuresTabContent: some View {
        helpCard(
            icon: "doc.text",
            color: accent,
            title: "Library, Markdown, Mermaid & Git Freshness",
            subtitle: "Fast, structured notes with live diagrams and code-change tracking.",
            points: [
                "**Instant Notes & Split View**: Press **⌘N** for a new note, **⌘D** for Today's Daily Note, or click **Split** in the toolbar to view two docs side-by-side.",
                "**Mermaid Diagrams**: Type **`/mermaid`** or paste any ` ```mermaid ` block (flowchart, sequence, state, ER) — renders live in Preview/Split with Light/Dark sync and offline fallback.",
                "**Git-Pinned Freshness**: Click **Pin Code** in any note header to pin a local source file's Git commit. If the code file changes later, AegisDocs automatically shows an orange **Stale** badge.",
                "**Images & Version History**: Insert/paste images into `attachments/` (auto-synced to iCloud Drive), and click the clock icon to browse & **1-click Restore** older snapshots."
            ]
        )

        helpCard(
            icon: "point.3.connected.trianglepath.dotted",
            color: Color(red: 0.16, green: 0.78, blue: 0.62),
            title: "4-Mode Knowledge Graph + Reach/Route + Export",
            subtitle: "Switch visual layouts in 1 click and share interactive maps offline.",
            points: [
                "**4 Visual Modes**: Switch anytime between **Cards** (glass node-cards in cluster sections), **Atlas** (radial star-map), **Orbital** (concentric cluster orbits), and **Layered** (left-to-right dependency columns).",
                "**Impact & Route Tracing**: Select any node → click **Upstream** (what it depends on), **Downstream** (what depends on it), or **Route** (click a second node to highlight the shortest path).",
                "**Export Share Card & HTML**: Click **Export** in Graph to save a **1200×630 PNG Share Card** (great for Slack/PRs) or a **Standalone Interactive HTML** file anyone can open in a browser."
            ]
        )

        helpCard(
            icon: "sparkles.rectangle.stack",
            color: .orange,
            title: "Visual Diagram Studio, Blueprints, Canvas & Repo Scanner",
            subtitle: "Architecture tools built for developers and teams.",
            points: [
                "**Visual Diagram Studio (⋯ Menu)**: Pick from **10 diagram templates** (*Architecture, Workflow, Sequence, Data Flow, State, ER, Deployment, API Gateway, AI Agent, Incident*), live-edit, save to Library, or export HTML.",
                "**Blueprint Explainer View**: Toggle **Explainer View** inside any Blueprint for a conclusion-first split layout + **Export Explainer** (4 visual styles, Light/Dark, Print-to-PDF).",
                "**Canvas Story Mode**: Create multiple 2D boards via **Boards (N)**, click **Story** for guided step-by-step camera walkthroughs, or **Export HTML** with Story Mode embedded.",
                "**Scan Repo → Architecture Map (⋯ Menu)**: Point AegisDocs at any local repository to detect dependency cycles & complexity hotspots, auto-generating a Diagnosis Doc, Architecture Canvas, and Fix-Task Blueprint."
            ]
        )

        helpCard(
            icon: "calendar",
            color: .red,
            title: "Tasks, Meetings & Native Apple Calendar Sync",
            subtitle: "Connect action items and meetings directly to your docs and macOS Calendar.",
            points: [
                "**Link to Docs**: Every Task and Meeting can attach multiple Library docs (`Link Doc`) — click any doc pill to jump straight to it.",
                "**1-Click Push to Apple Calendar**: Set a Due Date on a Task or schedule a Meeting, then click **Sync Calendar**. macOS will ask for Calendar permission once; AegisDocs creates/updates the event without duplicates (including linked `[[Doc]]` titles in notes).",
                "**Import from Apple Calendar**: Click **Import Calendar** to pull your next 14 days of Apple Calendar events into AegisDocs, then click **Create Note** on any meeting to open a linked Markdown Meeting Note ready for Voice Dictation."
            ]
        )

        helpCard(
            icon: "arrow.triangle.2.circlepath",
            color: .blue,
            title: "Live Sync Center, Auto-Update, AI Librarian & Settings (⌘,)",
            subtitle: "Everything cleanly organized inside the Settings popup dialog.",
            points: [
                "**Multi-Mac Cloud Sync (Settings → Cloud & Sync)**: Choose **iCloud Drive** (same Apple ID), **Google Drive** (auto-detected), or any **Custom Cloud Folder** (Dropbox / OneDrive / Git). `aegisdocs-mcp` follows the exact same folder.",
                "**Online Docs & Snippet Sync**: Open **Live Sync Center** to pull live web URLs into offline Markdown (with SHA-256 change detection), sync pinned code snippets from local files, and export snippets to **VS Code / Cursor**.",
                "**Built-in AI Librarian & Auto-Pilot Orbs**: Default **Built-in Offline** mode works immediately with 0 setup (or switch to Ollama / OpenAI / Anthropic / DeepSeek / Groq with Keychain security). Schedule background maintenance via **Auto-Pilot Orbs**.",
                "**1-Click In-Place Auto-Update**: Background checks, **Stable / Beta** channels, live download progress, SHA-256 + macOS code-signature verification, and automatic atomic **Install & Relaunch**."
            ]
        )
    }

    // MARK: - Tab 3: Living Library & 37-Tool MCP Hub

    @ViewBuilder
    private var livingMCPTabContent: some View {
        helpCard(
            icon: "brain.head.profile",
            color: accent,
            title: "Living Library Hub (⋯ Menu)",
            subtitle: "Docs that discover connections, flag drift, synthesize insights, and train your memory.",
            points: [
                "**Health Radar & Unlinked Mentions**: View your **Health Score (0–100%)**, auto-discover unlinked mentions of other docs (also shown live in the right **Connections** inspector), and fix orphans or stale docs.",
                "**Cross-Doc Synthesis**: Merge any folder/cluster into a single **Master Source-of-Truth** note with Mermaid map, key callouts, and `[[WikiLinks]]` back to all sources.",
                "**Shared MCP Blackboard**: Live feed of findings broadcasted by connected MCP servers and AI agents — click **Promote to Permanent Doc** to turn any finding into a curated note.",
                "**Active Recall Flashcards**: Tag any note with `#learn` or write `Q: ...` / `A: ...` lines to automatically generate spaced-repetition study cards (1d → 3d → 7d)."
            ]
        )

        helpCard(
            icon: "antenna.radiowaves.left.and.right",
            color: .green,
            title: "41 MCP Tools + Resources + Prompts",
            subtitle: "Use AegisDocs as the shared Source of Truth across Antigravity, Claude, Cursor & Codex.",
            points: [
                "**Setup**: Click **Connect MCP** (bottom-left sidebar) → click **Connect** for your AI client, then restart the client. Bundle skill available at `skills/aegisdocs/SKILL.md`.",
                "**Before Coding**: \"Call `get_build_context` on aegisdocs for Auth API, and check `get_library_health` for any outdated docs.\"",
                "**Tasks & Meetings**: AI agents can call `create_task`, `list_tasks`, and `create_meeting` linked directly to your docs.",
                "**Visual & Explainers**: Call `upsert_canvas_diagram`, `highlight_pr_impact`, or `generate_explainer_page` for interactive visuals.",
                "**Cross-MCP & Memory**: Use `broadcast_mcp_message`, `synthesize_cluster`, `get_sync_status`, and `record_session_learning`."
            ]
        )
    }

    // MARK: - Tab 4: Keyboard Shortcuts

    @ViewBuilder
    private var shortcutsTabContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Keyboard Shortcuts")
                .font(.headline)

            VStack(spacing: 8) {
                shortcutRow("⌘N", "Create a new Markdown Note instantly")
                shortcutRow("⌘D", "Open or create Today's Daily Note")
                shortcutRow("⌘⇧N", "Create a local .md file on disk")
                shortcutRow("⌘K", "Open Universal Command Palette (Search, Templates & Actions)")
                shortcutRow("⌘G", "Open 4-Mode Knowledge Graph")
                shortcutRow("⌘\\", "Toggle Left Sidebar")
                shortcutRow("⌘⌥\\", "Toggle Right Connections Inspector (Local Graph, Backlinks, Unlinked Mentions & Outline)")
                shortcutRow("⌘⇧D", "Global Hotkey — Summon AegisDocs from any app")
                shortcutRow("⌘T / ⌘W", "New Web Tab / Close Active Tab")
                shortcutRow("⌘R", "Run Code (inside Playground)")
                shortcutRow("⌘,", "Open Settings Popup (Theme, Modules, AI, Orbs, Sync & Updates)")
                shortcutRow("⌘?", "Open this Help & Guide window")
            }
            .padding(14)
            .background(AegisDS.cardFill)
            .clipShape(RoundedRectangle(cornerRadius: AegisDS.cardRadius))
            .overlay(RoundedRectangle(cornerRadius: AegisDS.cardRadius).stroke(AegisDS.cardBorder, lineWidth: 1))
        }
    }

    // MARK: - Components

    private func quickStepRow(number: Int, icon: String, color: Color, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            ZStack {
                Circle()
                    .fill(color.opacity(0.16))
                    .frame(width: 34, height: 34)
                Text("\(number)")
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(color)
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Image(systemName: icon)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(color)
                    Text(title)
                        .font(.callout.weight(.semibold))
                }
                Text(markdownInline(detail))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(AegisDS.cardFill)
        .clipShape(RoundedRectangle(cornerRadius: AegisDS.cardRadius))
        .overlay(RoundedRectangle(cornerRadius: AegisDS.cardRadius).stroke(AegisDS.cardBorder, lineWidth: 1))
    }

    private func helpCard(
        icon: String,
        color: Color,
        title: String,
        subtitle: String,
        points: [String]
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(color)
                    .frame(width: 32, height: 32)
                    .background(color.opacity(0.14))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.headline)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            VStack(alignment: .leading, spacing: 7) {
                ForEach(points, id: \.self) { point in
                    HStack(alignment: .top, spacing: 8) {
                        Text("•")
                            .foregroundStyle(color)
                            .fontWeight(.bold)
                        Text(markdownInline(point))
                            .font(.callout)
                            .foregroundStyle(.primary.opacity(0.92))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AegisDS.cardFill)
        .clipShape(RoundedRectangle(cornerRadius: AegisDS.cardRadius))
        .overlay(RoundedRectangle(cornerRadius: AegisDS.cardRadius).stroke(AegisDS.cardBorder, lineWidth: 1))
    }

    private func shortcutRow(_ keys: String, _ desc: String) -> some View {
        HStack {
            Text(keys)
                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(accent.opacity(0.14))
                .foregroundStyle(accent)
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .frame(width: 84, alignment: .leading)
            Text(desc)
                .font(.callout)
            Spacer()
        }
    }

    private func markdownInline(_ text: String) -> AttributedString {
        (try? AttributedString(markdown: text)) ?? AttributedString(text)
    }
}

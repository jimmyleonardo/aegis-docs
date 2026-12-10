import SwiftUI

struct HelpAboutSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var selectedTab: HelpTab = .guide

    enum HelpTab: String, CaseIterable, Identifiable {
        case guide = "Feature Guide"
        case mcp = "MCP & AI"
        case shortcuts = "Shortcuts"

        var id: String { rawValue }
    }

    private var accent: Color { AegisThemeManager.shared.accentColor }

    var body: some View {
        VStack(spacing: 0) {
            // Header / About Banner
            HStack(spacing: 16) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 60, height: 60)

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 8) {
                        Text("AegisDocs")
                            .font(.title2.bold())
                        Text("v2.0")
                            .font(.caption.monospaced().weight(.semibold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(accent.opacity(0.16))
                            .foregroundStyle(accent)
                            .clipShape(Capsule())
                    }
                    Text("Knowledge Graph, Markdown Notes, Project Blueprints & MCP Hub")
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

            // Clean Tab Selector
            HStack {
                Picker("Section", selection: $selectedTab) {
                    ForEach(HelpTab.allCases) { tab in
                        Text(tab.rawValue).tag(tab)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .frame(width: 360)
                Spacer()
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
            .background(Color(nsColor: .windowBackgroundColor))

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    switch selectedTab {
                    case .guide:
                        guideTabContent
                    case .mcp:
                        mcpTabContent
                    case .shortcuts:
                        shortcutsTabContent
                    }
                }
                .padding(20)
            }
        }
        .frame(width: 720, height: 640)
    }

    // MARK: - Tab 1: Complete Feature Guide

    @ViewBuilder
    private var guideTabContent: some View {
        helpCard(
            icon: "doc.text",
            color: accent,
            title: "1. Library & Markdown Notes (⌘N)",
            subtitle: "Organize Markdown notes, code snippets, web bookmarks, courses, and folders.",
            points: [
                "Click **New Note (⌘N)** to open a blank Markdown page immediately — auto-saved as you type.",
                "Type **`[[`** anywhere in a note to trigger **WikiLink autocomplete**. Click any `[[Link]]` in Preview mode to jump straight to that doc (or create it on the fly).",
                "Type **`/`** at the start of a line for Notion-style **Slash Commands** (`/h1`, `/code`, `/checklist`, `/callout`, `/table`, `/link`), and click checkboxes directly in Preview to toggle them.",
                "Click the **Photo** icon in the editor toolbar to **Insert or Paste Images** (stored in `attachments/` and auto-synced with iCloud Drive).",
                "Click **`Split`** in the top-right toolbar to view **two notes side-by-side**, or **`Connections`** to inspect **Local Graph**, **Backlinks**, **Outline (TOC)**, and **MCP Bus**.",
                "Press **`⌘D`** to open today's **Daily Note**, or **`⌘K`** (Command Palette) for instant search, Smart Templates, and quick actions."
            ]
        )

        helpCard(
            icon: "point.3.connected.trianglepath.dotted",
            color: Color(red: 0.22, green: 0.80, blue: 0.65),
            title: "2. Knowledge Graph & Clusters (⌘G)",
            subtitle: "Interactive visual map of your entire knowledge base, grouped into topic clusters.",
            points: [
                "Every note, snippet, course, bookmark, and local `.md` file appears as a **node**, connected by `[[WikiLinks]]`, inline `#tags`, and explicit typed relations.",
                "Related documents automatically group into color-coded **Clusters** with radial auras and floating cluster badges.",
                "**Single-click** a node to inspect its links and cluster; **Double-click** to open the document directly.",
                "Click the **sliders** button in the top-right to switch grouping mode (*Auto-Cluster / Category / Type / Primary Tag*), run **Auto-Link**, or tune layout forces."
            ]
        )

        helpCard(
            icon: "compass.drawing",
            color: .orange,
            title: "3. Project Blueprints (Build Mode)",
            subtitle: "Bundle support docs, architecture decisions, and checklists for building a feature.",
            points: [
                "Create a Blueprint for any feature or project (e.g., *Auth & Login v2 Rollout*).",
                "Attach notes, API specs, code snippets, or MCP findings via **Add Support Doc**.",
                "Click **`Copy AI Build Context`** to copy a structured Markdown blueprint ready to paste into any AI chat or read directly via MCP."
            ]
        )

        helpCard(
            icon: "rectangle.3.group",
            color: .blue,
            title: "4. Architecture Canvas (Multiple 2D Boards)",
            subtitle: "Free-form spatial whiteboards for mapping system diagrams and linking docs.",
            points: [
                "Click **`Boards (N)`** in the top-right to create multiple canvas boards, rename them, or switch between boards in one click.",
                "Click **Add Card** for free-form notes or **Drop Doc** to place any Library document onto the canvas.",
                "**Drag** cards anywhere, **double-click** to edit text or open the linked doc, and click the **`→`** arrow icon on a card to connect it to another card."
            ]
        )

        helpCard(
            icon: "ellipsis.circle",
            color: .secondary,
            title: "5. Customization, Sync & Tools (⋯ Menu)",
            subtitle: "Extra controls neatly tucked in the bottom-left menu.",
            points: [
                "**Theme & Button Colors**: Choose **Light / Dark / System** plus **8 curated accent presets** or a **Custom Color Picker**.",
                "**Grid / List View**: Switch Library between card Grid and compact List rows anytime.",
                "**Version History**: Click the clock icon in the editor top bar to browse automatic snapshots and **1-click Restore**.",
                "**iCloud Sync & Auto-Update**: Sync all notes, graphs, blueprints, canvases, and image attachments across Macs via iCloud Drive, and check GitHub Releases via **Check for Updates...**."
            ]
        )
    }

    // MARK: - Tab 2: MCP & AI Collaboration

    @ViewBuilder
    private var mcpTabContent: some View {
        helpCard(
            icon: "antenna.radiowaves.left.and.right",
            color: .green,
            title: "Connecting MCP (30 Tools + Resources + Prompts)",
            subtitle: "Let Antigravity, Claude, Cursor, Windsurf, and Gemini CLI read & update AegisDocs live.",
            points: [
                "Click **Connect MCP** in the bottom-left sidebar → click **Connect** next to your AI client, then restart the client.",
                "Supports full MCP protocol: **30 Tools**, attachable **Resources** (`aegisdocs://clusters`, `blueprints`, `doc/<id>`), and built-in **Prompts** (`build_feature`, `cross_mcp_handoff`, `graph_cleanup`).",
                "Every AI edit (`update_doc`, `append_to_doc`) automatically saves a **Version History** snapshot tagged `MCP` so you can always review or restore."
            ]
        )

        helpCard(
            icon: "sparkles",
            color: accent,
            title: "Example AI Prompts",
            subtitle: "Use AegisDocs as a shared memory bus across your MCP ecosystem.",
            points: [
                "**Pull build context before coding**: \"Call `get_build_context` on aegisdocs for Auth API, then help me implement the login flow.\"",
                "**Cross-MCP handoff (`aegisceptor` / `aegisquery` / `aegisgate`)**: \"Publish these endpoint findings into aegisdocs using `publish_finding` in cluster 'Auth & Security' and link to 'JWT Token Flow'.\"",
                "**Flag outdated docs**: Passing `supersedes` in `publish_finding` automatically marks older docs with a red **Needs Update (Superseded)** banner.",
                "**Compounding session memory**: \"Call `record_session_learning` on aegisdocs to save this bug's root cause and fix into our Backend folder.\""
            ]
        )
    }

    // MARK: - Tab 3: Keyboard Shortcuts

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
                shortcutRow("⌘G", "Open Knowledge Graph & Clusters")
                shortcutRow("⌘\\", "Toggle Left Sidebar")
                shortcutRow("⌘⌥\\", "Toggle Connections Inspector (Local Graph, Backlinks & Outline)")
                shortcutRow("⌘⇧D", "Global Hotkey — Summon AegisDocs from any app")
                shortcutRow("⌘T / ⌘W", "New Web Tab / Close Active Tab")
                shortcutRow("⌘R", "Run Code (inside Playground)")
                shortcutRow("⌘?", "Open this Help & Guide window")
            }
            .padding(14)
            .background(AegisDS.cardFill)
            .clipShape(RoundedRectangle(cornerRadius: AegisDS.cardRadius))
            .overlay(RoundedRectangle(cornerRadius: AegisDS.cardRadius).stroke(AegisDS.cardBorder, lineWidth: 1))
        }
    }

    // MARK: - Components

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
                    .frame(width: 30, height: 30)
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
                            .foregroundStyle(.primary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .padding(.leading, 4)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AegisDS.cardFill)
        .clipShape(RoundedRectangle(cornerRadius: AegisDS.cardRadius))
        .overlay(RoundedRectangle(cornerRadius: AegisDS.cardRadius).stroke(AegisDS.cardBorder, lineWidth: 1))
    }

    private func shortcutRow(_ keys: String, _ desc: String) -> some View {
        HStack(spacing: 14) {
            Text(keys)
                .font(.system(size: 12.5, weight: .semibold, design: .monospaced))
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .frame(minWidth: 88)
                .background(Color.primary.opacity(0.08))
                .clipShape(RoundedRectangle(cornerRadius: 6))
            Text(desc)
                .font(.callout)
                .foregroundStyle(.primary.opacity(0.88))
            Spacer()
        }
    }

    private func markdownInline(_ text: String) -> AttributedString {
        (try? AttributedString(markdown: text)) ?? AttributedString(text)
    }
}

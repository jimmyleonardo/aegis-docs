import SwiftUI

struct HelpAboutSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            // Header / About Banner
            HStack(spacing: 16) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14)
                        .fill(
                            LinearGradient(
                                colors: [
                                    Color(red: 0.16, green: 0.12, blue: 0.42),
                                    Color(red: 0.36, green: 0.22, blue: 0.72),
                                    Color(red: 0.12, green: 0.44, blue: 0.78)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 60, height: 60)
                    Image(systemName: "books.vertical.fill")
                        .font(.system(size: 28, weight: .bold))
                        .foregroundStyle(.white)
                }

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 8) {
                        Text("AegisDocs")
                            .font(.title.bold())
                        Text("v1.2.0")
                            .font(.caption.monospaced().weight(.semibold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Color.accentColor.opacity(0.16))
                            .foregroundStyle(Color.accentColor)
                            .clipShape(Capsule())
                    }
                    Text("Created by **Jimmy Leonardo** · MIT Open Source License")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Text("Documentation Browser, Step-by-Step Learning Hub & MCP Knowledge Engine")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }

                Spacer()

                Button("Done") { dismiss() }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .keyboardShortcut(.cancelAction)
            }
            .padding(18)
            .background(.bar)

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    // Quick Guide Sections
                    helpSection(
                        icon: "magnifyingglass.circle.fill",
                        color: .blue,
                        title: "1. Search Docs & Online Tutorials",
                        points: [
                            "Type any topic in the left search box (e.g. NavigationStack, StateFlow, Coroutines) to search your local library.",
                            "Scroll down in search results to 1-click search Apple Developer, Android Developers, Kotlin Docs, MDN, Medium, Dev.to, or YouTube directly inside AegisDocs.",
                            "While reading any web article, click Save Bookmark, Save Offline (.webarchive), Reader Mode, or Add to Course."
                        ]
                    )

                    helpSection(
                        icon: "graduationcap.fill",
                        color: .purple,
                        title: "2. Learn Step-by-Step (Courses & Playground)",
                        points: [
                            "Open any course under Learn to study step by step with Markdown explanations, interactive Run Code (▶) playgrounds, practice exercises, and self-check quizzes.",
                            "Flag tricky steps with Needs Review and write takeaways in My Notes — AI agents can read your Needs Review queue via MCP to re-explain concepts simply.",
                            "Click Playground in the toolbar anytime to test Swift, JavaScript (built-in JavaScriptCore), Python 3, or Bash code."
                        ]
                    )

                    helpSection(
                        icon: "cpu.fill",
                        color: .green,
                        title: "3. Connect MCP (Antigravity, Claude, Cursor, AegisCeptor)",
                        points: [
                            "Click the MCP button in the toolbar and click Connect on your AI client — zero manual JSON editing needed.",
                            "Ask your AI to generate a complete step-by-step course (create_learning_path) with runnable code & quizzes; AegisDocs live-reloads it automatically.",
                            "AI tools can also query your docs, snippets, offline pages, and linked local Markdown/OpenAPI folders using search_knowledge, get_doc, and fetch_doc_page."
                        ]
                    )

                    helpSection(
                        icon: "icloud.fill",
                        color: .cyan,
                        title: "4. Sync Across Macs with iCloud Drive",
                        points: [
                            "Click Sync & Backup (cloud icon) in the toolbar → Enable iCloud Drive Sync.",
                            "Both AegisDocs.app and aegisdocs-mcp automatically sync via iCloud Drive/AegisDocs across all your Macs."
                        ]
                    )

                    // Keyboard Shortcuts
                    VStack(alignment: .leading, spacing: 10) {
                        Label("Keyboard Shortcuts", systemImage: "keyboard.fill")
                            .font(.headline)

                        VStack(spacing: 6) {
                            shortcutRow("⌘⇧D", "Global Shortcut — Summon AegisDocs & focus Search from any app")
                            shortcutRow("⌘K", "Focus Search / Quick Search")
                            shortcutRow("⌘\\", "Hide or Show Left Panel (Full-width reading)")
                            shortcutRow("⌘N", "New URL Bookmark / Code Snippet / Cheat Sheet")
                            shortcutRow("⌘T", "Open a New Web Tab")
                            shortcutRow("⌘W", "Close Active Tab")
                            shortcutRow("⌘R", "Run Code (inside Playground)")
                            shortcutRow("⌘⇧E / ⌘⇧I", "Export / Import JSON Backup")
                        }
                        .padding(12)
                        .background(Color(nsColor: .controlBackgroundColor))
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                    }

                    // Footer Credit
                    HStack {
                        Text("© 2026 Jimmy Leonardo · Part of the Aegis Developer Suite")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                    }
                    .padding(.top, 4)
                }
                .padding(20)
            }
        }
        .frame(width: 680, height: 620)
    }

    private func helpSection(icon: String, color: Color, title: String, points: [String]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(title, systemImage: icon)
                .font(.headline)
                .foregroundStyle(color)
            VStack(alignment: .leading, spacing: 6) {
                ForEach(points, id: \.self) { point in
                    HStack(alignment: .top, spacing: 8) {
                        Text("•").foregroundStyle(.secondary)
                        Text(point)
                            .font(.subheadline)
                            .foregroundStyle(.primary)
                    }
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(nsColor: .controlBackgroundColor))
            .clipShape(RoundedRectangle(cornerRadius: 10))
        }
    }

    private func shortcutRow(_ keys: String, _ desc: String) -> some View {
        HStack(spacing: 12) {
            Text(keys)
                .font(.system(size: 12.5, weight: .semibold, design: .monospaced))
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .frame(minWidth: 90)
                .background(Color.secondary.opacity(0.14))
                .clipShape(RoundedRectangle(cornerRadius: 5))
            Text(desc)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Spacer()
        }
    }
}

import SwiftUI

/// In-app guide for the Knowledge OS. Mirrors docs/USER_GUIDE.md.
struct KnowledgeGuideSheet: View {
    @Environment(\.dismiss) private var dismiss
    var onNavigate: (WorkspaceSpace) -> Void = { _ in }

    struct Step: Identifiable { let id = UUID(); let title: String; let detail: String }
    struct Section: Identifiable {
        let id = UUID()
        let icon: String
        let title: String
        let summary: String
        let space: WorkspaceSpace?
        let steps: [Step]
    }

    private let quickStart: [Step] = [
        Step(title: "Fill your library", detail: "Click New Note (⌘N), or open the vault folder (⚙︎ on Home → Show in Finder) and drop .md files there. They are imported automatically."),
        Step(title: "Choose an AI", detail: "Settings → AI Librarian: pick Claude/OpenAI (add an API key) or Ollama (local). Without AI, search and healing still work; only written answers do not."),
        Step(title: "Press Heal now", detail: "On Home. This builds the search index and checks the library (broken links, duplicates, outdated docs)."),
        Step(title: "Connect Claude Code / Cursor", detail: "Click Connect MCP at the bottom left. Agents in your IDE can then read your docs and Work Items."),
        Step(title: "Map a repo", detail: "Architecture → Choose repo. You will see which modules have no docs yet.")
    ]

    private var sections: [Section] {
        [
            Section(icon: "house", title: "Home", summary: "Library health at a glance: what is broken and what is in progress.", space: .home, steps: [
                Step(title: "Health", detail: "100% = no problems. It drops with broken links, outdated docs or duplicates."),
                Step(title: "Auto / Review", detail: "Review: every fix waits for your approval. Auto: small, safe fixes are applied automatically."),
                Step(title: "Heal now", detail: "Run the checks now (they also run every 10 minutes).")
            ]),
            Section(icon: "sparkles", title: "Ask Library", summary: "Ask anything; answers come only from your docs, always with sources.", space: .ask, steps: [
                Step(title: "Ask", detail: "Type a question and press Enter. Numbers like [1] [2] are sources; click one to open the doc."),
                Step(title: "Save answers", detail: "Save as doc keeps a good answer as a new doc, so the library keeps learning.")
            ]),
            Section(icon: "tray.full", title: "Work Items", summary: "Ideas, PRDs, bugs and tasks. This is what AI agents read.", space: .workItems, steps: [
                Step(title: "Create", detail: "Click New. Pick a type (Idea/PRD/Bug/Task) and write a description plus acceptance criteria (testable conditions for done)."),
                Step(title: "Use AI", detail: "Draft criteria writes acceptance criteria. Break into tasks splits a PRD into small tasks."),
                Step(title: "Workflow", detail: "Drag cards: Inbox → Spec'd → Ready. Agents (Claude Code) claim Ready tasks via MCP and move them to Running, then In Review."),
                Step(title: "Without MCP", detail: "Click Copy agent context and paste it into any agent chat.")
            ]),
            Section(icon: "cross.case", title: "Heal Queue", summary: "Suggested fixes for your library.", space: .heal, steps: [
                Step(title: "Apply / Dismiss", detail: "Read the diff (red = removed, green = added), then Apply or Dismiss. Every change goes into version history, so it can be undone."),
                Step(title: "Code drift", detail: "The doc is older than its code. Generate AI update rewrites it against the latest code. Mark reviewed means you checked and it is still correct."),
                Step(title: "Learns from you", detail: "Fix types you often dismiss are applied automatically less often.")
            ]),
            Section(icon: "point.3.filled.connected.trianglepath.dotted", title: "Architecture", summary: "A map of your repo: modules, dependencies, and modules without docs.", space: .architecture, steps: [
                Step(title: "Map", detail: "Choose repo → pick the repo folder. Click a module to see its docs, dependencies and largest files."),
                Step(title: "Markers", detail: "Red 'no docs' = undocumented. Orange triangle = its docs are outdated. Dashed red line = circular dependency."),
                Step(title: "Actions", detail: "Save the diagnosis as a doc, create a walkthrough of the latest commit, or export interactive HTML.")
            ]),
            Section(icon: "tablecells", title: "Databases", summary: "All docs and tasks as a table or board, Notion-style.", space: .databases, steps: [
                Step(title: "Status", detail: "Click the Status column to change it, or drag cards in Board mode.")
            ]),
            Section(icon: "chart.xyaxis.line", title: "Insights", summary: "Measure search quality and AI usage.", space: .insights, steps: [
                Step(title: "RAG Evals", detail: "Run eval compares search strategies. Higher MRR is better. Use best configuration switches to the winner."),
                Step(title: "Usage", detail: "How many searches, AI calls, tokens and agent tool calls were used."),
                Step(title: "Healing", detail: "What share of suggested fixes you accepted, per type.")
            ]),
            Section(icon: "person.2", title: "Team (no server)", summary: "Share the library through git or a shared folder. Settings under ⚙︎ on Home → Collaboration.", space: nil, steps: [
                Step(title: "Git", detail: "Create an empty private repo on GitHub/GitLab, choose Git and paste its URL. Teammates use the same URL. Syncs every minute."),
                Step(title: "Shared folder", detail: "Share a folder via iCloud Drive, Dropbox or Google Drive, choose Shared folder and pick it."),
                Step(title: "Conflicts", detail: "If two people edit the same doc, yours stays and theirs appears in the Heal Queue as a diff. Nobody is overwritten.")
            ]),
            Section(icon: "lock.shield", title: "Privacy", summary: "Settings under ⚙︎ on Home.", space: nil, steps: [
                Step(title: "Local-only", detail: "Nothing is sent to hosted AI. Uses Apple embeddings and Ollama."),
                Step(title: "Redact secrets", detail: "API keys, tokens, passwords and emails are redacted before anything is sent to hosted AI.")
            ])
        ]
    }

    private let agentPrompt = "Use aegisdocs: call next_task for my repo, then get_task_context. Implement it with tests, run the build, then report_progress with status review and any lesson learned."

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("AegisDocs Guide").font(.title2.bold())
                    Text("The source of truth for your docs, tasks and AI agents.").font(.callout).foregroundStyle(.secondary)
                }
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }
            .padding(20)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    KOSCard {
                        VStack(alignment: .leading, spacing: 10) {
                            KOSSectionHeader(title: "Get started in 5 steps", icon: "flag.checkered")
                            ForEach(Array(quickStart.enumerated()), id: \.element.id) { i, step in
                                HStack(alignment: .top, spacing: 10) {
                                    Text("\(i + 1)").font(.system(size: 12, weight: .bold)).foregroundStyle(.white)
                                        .frame(width: 22, height: 22).background(Circle().fill(AegisDS.accent))
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(step.title).font(.system(size: 13, weight: .semibold))
                                        Text(step.detail).font(.system(size: 12.5)).foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }
                    }

                    ForEach(sections) { section in
                        KOSCard {
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Label(section.title, systemImage: section.icon).font(.system(size: 14, weight: .semibold))
                                    Spacer()
                                    if let space = section.space {
                                        Button("Open") { dismiss(); onNavigate(space) }.buttonStyle(.link)
                                    }
                                }
                                Text(section.summary).font(.system(size: 12.5)).foregroundStyle(.secondary)
                                ForEach(section.steps) { step in
                                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                                        Text("•").foregroundStyle(AegisDS.accent)
                                        Text("**\(step.title)**: \(step.detail)").font(.system(size: 12.5))
                                    }
                                }
                            }
                        }
                    }

                    KOSCard {
                        VStack(alignment: .leading, spacing: 8) {
                            KOSSectionHeader(title: "Example prompt for Claude Code", icon: "terminal")
                            Text(agentPrompt).font(.system(size: 12, design: .monospaced)).textSelection(.enabled)
                                .padding(10).frame(maxWidth: .infinity, alignment: .leading)
                                .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.05)))
                            Button("Copy") {
                                NSPasteboard.general.clearContents()
                                NSPasteboard.general.setString(agentPrompt, forType: .string)
                            }
                        }
                    }
                }
                .padding(20)
            }
        }
        .frame(width: 640, height: 720)
    }
}

import AppKit
import SwiftUI

struct MenuBarQuickLauncher: View {
    @Environment(DocStore.self) private var store
    @Environment(\.openWindow) private var openWindow

    enum LauncherMode: String, CaseIterable, Identifiable {
        case capture = "Quick Capture"
        case search = "Quick Search"
        var id: String { rawValue }
    }

    enum CaptureKind: String, CaseIterable, Identifiable {
        case note = "Note"
        case snippet = "Snippet"
        case url = "URL"
        case task = "Task"
        var id: String { rawValue }
    }

    @State private var mode: LauncherMode = .capture
    @State private var captureKind: CaptureKind = .note
    @State private var captureTitle: String = ""
    @State private var captureBody: String = ""
    @State private var captureFeedback: String? = nil
    @State private var query: String = ""

    private var accent: Color { AegisThemeManager.shared.accentColor }

    private var matches: [DocItem] {
        Array(store.search(query: query).prefix(8))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Mode Switcher
            HStack(spacing: 6) {
                ForEach(LauncherMode.allCases) { m in
                    AegisFilterPillButton(title: m.rawValue, isSelected: mode == m) {
                        mode = m
                    }
                }
                Spacer()
                Text("⌘⇧D")
                    .font(.caption2.monospaced())
                    .foregroundStyle(.tertiary)
            }

            if mode == .capture {
                quickCaptureBody
            } else {
                quickSearchBody
            }

            Divider().opacity(0.45)

            HStack {
                Button {
                    activateMainWindow()
                } label: {
                    Label("Open AegisDocs", systemImage: "macwindow")
                }
                .buttonStyle(AegisPrimaryButtonStyle())

                Spacer()

                Button("Quit") {
                    NSApp.terminate(nil)
                }
                .buttonStyle(AegisSecondaryButtonStyle())
            }
        }
        .padding(14)
        .frame(width: 390)
    }

    private var quickCaptureBody: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                ForEach(CaptureKind.allCases) { k in
                    AegisFilterPillButton(title: k.rawValue, isSelected: captureKind == k) {
                        captureKind = k
                    }
                }
            }

            TextField(
                captureKind == .url ? "https://... or page title" : (captureKind == .task ? "Task title..." : "Quick title..."),
                text: $captureTitle
            )
            .textFieldStyle(AegisTextFieldStyle())
            .onSubmit { saveCapture() }

            TextEditor(text: $captureBody)
                .font(.system(size: 12.5, design: captureKind == .snippet ? .monospaced : .default))
                .scrollContentBackground(.hidden)
                .padding(8)
                .frame(height: 86)
                .background(Color(nsColor: .textBackgroundColor).opacity(0.85))
                .clipShape(RoundedRectangle(cornerRadius: AegisDS.controlRadius))
                .overlay(RoundedRectangle(cornerRadius: AegisDS.controlRadius).stroke(AegisDS.cardBorder, lineWidth: 1))

            HStack(spacing: 8) {
                Button {
                    if let clip = NSPasteboard.general.string(forType: .string) {
                        if captureKind == .url && captureTitle.isEmpty {
                            captureTitle = clip.trimmingCharacters(in: .whitespacesAndNewlines)
                        } else {
                            captureBody = clip
                        }
                    }
                } label: {
                    Label("Paste Clipboard", systemImage: "doc.on.clipboard")
                }
                .buttonStyle(AegisSecondaryButtonStyle())

                Spacer()

                Button {
                    saveCapture()
                } label: {
                    Label("Save \(captureKind.rawValue)", systemImage: "checkmark")
                }
                .buttonStyle(AegisPrimaryButtonStyle())
                .disabled(captureTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && captureBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }

            if let fb = captureFeedback {
                Label(fb, systemImage: "checkmark.circle.fill")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.green)
            }
        }
    }

    private var quickSearchBody: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField("Search notes, snippets & URLs...", text: $query)
                .textFieldStyle(AegisTextFieldStyle())

            if matches.isEmpty {
                Text("No matches found")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 16)
            } else {
                ScrollView {
                    VStack(spacing: 5) {
                        ForEach(matches) { item in
                            HStack(spacing: 8) {
                                Image(systemName: item.kind.systemImage)
                                    .foregroundStyle(accent)
                                    .frame(width: 18)

                                Button {
                                    store.openInTab(item)
                                    activateMainWindow()
                                } label: {
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(item.title)
                                            .font(.callout.weight(.medium))
                                            .lineLimit(1)
                                        Text((item.folderName ?? item.category.rawValue) + " · " + item.kind.shortLabel)
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                }
                                .buttonStyle(.plain)

                                Button {
                                    let payload = item.kind == .snippet ? item.code : (item.kind == .url ? (item.urlString ?? item.title) : item.notesMarkdown)
                                    store.copyToClipboard(payload, label: "Copied \(item.title)")
                                } label: {
                                    Image(systemName: "doc.on.doc")
                                        .font(.caption)
                                }
                                .buttonStyle(AegisIconButtonStyle())
                                .help("Copy Content")
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(AegisDS.cardFill)
                            .clipShape(RoundedRectangle(cornerRadius: AegisDS.controlRadius))
                        }
                    }
                }
                .frame(maxHeight: 220)
            }
        }
    }

    private func saveCapture() {
        let t = captureTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let b = captureBody.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty || !b.isEmpty else { return }

        switch captureKind {
        case .note:
            let doc = DocItem(
                title: t.isEmpty ? "Quick Note \(Date().formatted(date: .abbreviated, time: .shortened))" : t,
                subtitle: "Quick Capture",
                kind: .note,
                category: .other,
                notesMarkdown: b.isEmpty ? "# \(t)\n" : b,
                tags: ["quick-capture"]
            )
            store.items.insert(doc, at: 0)
            store.save()
            store.graphRevision += 1
            captureFeedback = "Saved Note '\(doc.title)'"

        case .snippet:
            let doc = DocItem(
                title: t.isEmpty ? "Quick Snippet" : t,
                subtitle: "Quick Capture Snippet",
                kind: .snippet,
                category: .swift,
                code: b.isEmpty ? t : b,
                language: "swift",
                tags: ["snippet", "quick-capture"]
            )
            store.items.insert(doc, at: 0)
            store.save()
            store.graphRevision += 1
            captureFeedback = "Saved Snippet '\(doc.title)'"

        case .url:
            let rawURL = t.hasPrefix("http") ? t : (b.hasPrefix("http") ? b : "https://\(t)")
            let doc = DocItem(
                title: t.hasPrefix("http") ? (URL(string: rawURL)?.host ?? rawURL) : t,
                subtitle: rawURL,
                kind: .url,
                category: .web,
                urlString: rawURL,
                notesMarkdown: b,
                tags: ["bookmark", "quick-capture"]
            )
            store.items.insert(doc, at: 0)
            store.save()
            store.graphRevision += 1
            captureFeedback = "Saved URL '\(doc.title)'"

        case .task:
            store.addTask(
                title: t.isEmpty ? b : t,
                notes: t.isEmpty ? "" : b,
                priority: .medium,
                dueDate: Date().addingTimeInterval(3600)
            )
            captureFeedback = "Added Task '\(t.isEmpty ? b : t)'"
        }

        captureTitle = ""
        captureBody = ""
        Task {
            try? await Task.sleep(for: .seconds(2.2))
            captureFeedback = nil
        }
    }

    private func activateMainWindow() {
        NSApp.activate(ignoringOtherApps: true)
        if let win = NSApp.windows.first(where: { $0.canBecomeKey }) {
            win.makeKeyAndOrderFront(nil)
        } else {
            openWindow(id: "main")
        }
    }
}

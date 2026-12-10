import AppKit
import SwiftUI

struct LocalDocReaderView: View {
    @Environment(DocStore.self) private var store
    let filePath: String

    @State private var content: String = ""
    @State private var loadError: String?
    @State private var mode: MarkdownEditorMode = .split
    @State private var isDirty: Bool = false
    @State private var saveTask: Task<Void, Never>?

    private var fileURL: URL { URL(fileURLWithPath: filePath) }
    private var fileExtension: String { fileURL.pathExtension.lowercased() }
    private var isMarkdownFile: Bool { fileExtension == "md" || fileExtension == "markdown" }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: isMarkdownFile ? "doc.richtext" : "doc.text.fill")
                    .font(.title3)
                    .foregroundStyle(isMarkdownFile ? Color(red: 0.56, green: 0.44, blue: 1.0) : .teal)
                VStack(alignment: .leading, spacing: 2) {
                    Text(fileURL.lastPathComponent)
                        .font(.headline)
                    Text(filePath)
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer()

                if isMarkdownFile {
                    Picker("Mode", selection: $mode) {
                        ForEach(MarkdownEditorMode.allCases) { m in
                            Label(m.rawValue, systemImage: m.icon).tag(m)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .frame(width: 200)

                    Text(isDirty ? "Saving..." : "Saved")
                        .font(.caption2.monospaced())
                        .foregroundStyle(isDirty ? .orange : .secondary)
                }

                Button {
                    loadFile()
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .buttonStyle(.bordered)
                .controlSize(.regular)
                .help("Reload from Disk")

                Button {
                    store.copyToClipboard(content, label: "Copied file contents!")
                } label: {
                    Image(systemName: "doc.on.doc")
                }
                .buttonStyle(.bordered)
                .controlSize(.regular)
                .help("Copy All")

                Button {
                    NSWorkspace.shared.activateFileViewerSelecting([fileURL])
                } label: {
                    Image(systemName: "folder")
                }
                .buttonStyle(.bordered)
                .controlSize(.regular)
                .help("Reveal in Finder")
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(.bar)

            Divider()

            if let loadError {
                ContentUnavailableView("Unable to Read File", systemImage: "exclamationmark.triangle", description: Text(loadError))
            } else if isMarkdownFile {
                Group {
                    switch mode {
                    case .edit:
                        localEditorPane
                    case .preview:
                        localPreviewPane
                    case .split:
                        HSplitView {
                            localEditorPane
                                .frame(minWidth: 260, maxWidth: .infinity)
                            localPreviewPane
                                .frame(minWidth: 260, maxWidth: .infinity)
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(nsColor: .textBackgroundColor))
            } else {
                ScrollView {
                    Text(SyntaxHighlighter.highlight(content, language: fileExtension))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(20)
                }
                .background(Color(nsColor: .textBackgroundColor))
            }
        }
        .onAppear { loadFile() }
        .onChange(of: filePath) { _, _ in
            flushSave()
            loadFile()
        }
        .onDisappear { flushSave() }
    }

    private var localEditorPane: some View {
        TextEditor(text: $content)
            .font(.system(size: 14, design: .monospaced))
            .scrollContentBackground(.hidden)
            .padding(.horizontal, 22)
            .padding(.vertical, 16)
            .onChange(of: content) { _, _ in
                scheduleAutoSave()
            }
    }

    private var localPreviewPane: some View {
        ScrollView {
            ObsidianMarkdownRenderer(markdown: content) { wikiTarget in
                store.openOrCreateWikiLink(title: wikiTarget)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 24)
            .padding(.vertical, 18)
        }
    }

    private func loadFile() {
        do {
            content = try String(contentsOf: fileURL, encoding: .utf8)
            loadError = nil
            isDirty = false
        } catch {
            loadError = error.localizedDescription
        }
    }

    private func scheduleAutoSave() {
        guard isMarkdownFile else { return }
        isDirty = true
        saveTask?.cancel()
        saveTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            flushSave()
        }
    }

    private func flushSave() {
        saveTask?.cancel()
        guard isDirty, isMarkdownFile else { return }
        do {
            try content.write(to: fileURL, atomically: true, encoding: .utf8)
            isDirty = false
            store.graphRevision += 1
        } catch {
            store.showToast("Failed to save \(fileURL.lastPathComponent): \(error.localizedDescription)")
        }
    }
}

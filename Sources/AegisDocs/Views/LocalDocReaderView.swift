import AppKit
import SwiftUI

struct LocalDocReaderView: View {
    @Environment(DocStore.self) private var store
    let filePath: String

    @State private var content: String = ""
    @State private var loadError: String?

    private var fileURL: URL { URL(fileURLWithPath: filePath) }
    private var fileExtension: String { fileURL.pathExtension.lowercased() }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: "doc.text.fill")
                    .font(.title3)
                    .foregroundStyle(.teal)
                VStack(alignment: .leading, spacing: 2) {
                    Text(fileURL.lastPathComponent)
                        .font(.headline)
                    Text(filePath)
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                Button {
                    loadFile()
                } label: {
                    Label("Reload", systemImage: "arrow.clockwise")
                }
                .buttonStyle(.bordered)
                .controlSize(.large)

                Button {
                    store.copyToClipboard(content, label: "Copied file contents!")
                } label: {
                    Label("Copy All", systemImage: "doc.on.doc")
                }
                .buttonStyle(.bordered)
                .controlSize(.large)

                Button {
                    NSWorkspace.shared.activateFileViewerSelecting([fileURL])
                } label: {
                    Label("Reveal in Finder", systemImage: "folder")
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(.bar)

            Divider()

            if let loadError {
                ContentUnavailableView("Unable to Read File", systemImage: "exclamationmark.triangle", description: Text(loadError))
            } else {
                ScrollView {
                    if fileExtension == "md" || fileExtension == "markdown" {
                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(Array(content.components(separatedBy: "\n").enumerated()), id: \.offset) { _, line in
                                markdownLine(line)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(24)
                    } else {
                        Text(SyntaxHighlighter.highlight(content, language: fileExtension))
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(20)
                    }
                }
                .background(Color(nsColor: .textBackgroundColor))
            }
        }
        .onAppear { loadFile() }
        .onChange(of: filePath) { _, _ in loadFile() }
    }

    private func loadFile() {
        do {
            content = try String(contentsOf: fileURL, encoding: .utf8)
            loadError = nil
        } catch {
            loadError = error.localizedDescription
        }
    }

    @ViewBuilder
    private func markdownLine(_ line: String) -> some View {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty {
            Spacer().frame(height: 4)
        } else if trimmed.hasPrefix("# ") {
            Text(inlineMarkdown(String(trimmed.dropFirst(2)))).font(.title.bold()).padding(.top, 8)
        } else if trimmed.hasPrefix("## ") {
            Text(inlineMarkdown(String(trimmed.dropFirst(3)))).font(.title2.bold()).padding(.top, 6)
        } else if trimmed.hasPrefix("### ") {
            Text(inlineMarkdown(String(trimmed.dropFirst(4)))).font(.title3.bold()).padding(.top, 4)
        } else if trimmed.hasPrefix("- ") || trimmed.hasPrefix("* ") {
            HStack(alignment: .top, spacing: 8) {
                Text("•").foregroundStyle(.secondary)
                Text(inlineMarkdown(String(trimmed.dropFirst(2)))).textSelection(.enabled)
            }
        } else {
            Text(inlineMarkdown(trimmed)).textSelection(.enabled)
        }
    }

    private func inlineMarkdown(_ text: String) -> AttributedString {
        (try? AttributedString(markdown: text)) ?? AttributedString(text)
    }
}

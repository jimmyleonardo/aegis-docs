import SwiftUI

struct SnippetDetailView: View {
    @Environment(DocStore.self) private var store
    let item: DocItem

    @State private var isEditingInline = false
    @State private var draftCode = ""
    @State private var draftNotes = ""
    @State private var copiedRecently = false
    @State private var isRunningSnippet = false
    @State private var snippetRunResult: CodeRunResult?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                headerSection
                Divider()
                codeSection
                if !item.notesMarkdown.isEmpty || isEditingInline {
                    notesSection
                }
            }
            .padding(20)
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .onChange(of: item.id) { _, _ in
            isEditingInline = false
        }
    }

    private var headerSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Label(item.category.rawValue, systemImage: item.category.systemImage)
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(item.category.accentColor.opacity(0.15))
                            .foregroundStyle(item.category.accentColor)
                            .clipShape(Capsule())

                        Label(item.kind.shortLabel, systemImage: item.kind.systemImage)
                            .font(.caption.weight(.medium))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(item.kind.badgeColor.opacity(0.15))
                            .foregroundStyle(item.kind.badgeColor)
                            .clipShape(Capsule())

                        Text(item.language.uppercased())
                            .font(.caption2.monospaced().bold())
                            .foregroundStyle(.secondary)
                    }

                    Text(item.title)
                        .font(.title2.bold())
                        .textSelection(.enabled)

                    if !item.subtitle.isEmpty {
                        Text(item.subtitle)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }

                Spacer()

                HStack(spacing: 10) {
                    Button {
                        store.toggleFavorite(item)
                    } label: {
                        Image(systemName: item.isFavorite ? "star.fill" : "star")
                            .foregroundStyle(item.isFavorite ? .yellow : .secondary)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                    .help("Toggle Favorite")

                    if isEditingInline {
                        Button("Cancel") {
                            isEditingInline = false
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.large)

                        Button("Save") {
                            var updated = item
                            updated.code = draftCode
                            updated.notesMarkdown = draftNotes
                            store.update(updated)
                            isEditingInline = false
                            store.showToast("Saved changes")
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                    } else {
                        Button {
                            draftCode = item.code
                            draftNotes = item.notesMarkdown
                            isEditingInline = true
                        } label: {
                            Label("Quick Edit", systemImage: "square.and.pencil")
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.large)

                        Button {
                            store.editingItem = item
                        } label: {
                            Image(systemName: "slider.horizontal.3")
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.large)
                        .help("Edit Metadata & Tags")
                    }
                }
            }

            HStack(spacing: 8) {
                ForEach(item.tags, id: \.self) { tag in
                    Text("#\(tag)")
                        .font(.caption)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Color.secondary.opacity(0.12))
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                }

                Spacer()

                if let urlString = item.urlString, !urlString.isEmpty {
                    Button {
                        store.openURLInNewTab(title: item.title, urlString: urlString)
                    } label: {
                        Label("Open Reference URL in Tab", systemImage: "globe")
                            .font(.caption)
                    }
                    .buttonStyle(.link)
                }
            }
        }
    }

    private var codeSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Label("Code (\(item.language))", systemImage: "chevron.left.forwardslash.chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()

                if case .available = CodeRunnerService.availability(for: item.language) {
                    Button {
                        let codeToRun = isEditingInline ? draftCode : item.code
                        isRunningSnippet = true
                        Task {
                            let res = await CodeRunnerService.run(code: codeToRun, language: item.language)
                            await MainActor.run {
                                snippetRunResult = res
                                isRunningSnippet = false
                            }
                        }
                    } label: {
                        if isRunningSnippet {
                            ProgressView().controlSize(.small)
                        } else {
                            Label("Run Code", systemImage: "play.fill")
                                .font(.subheadline.weight(.semibold))
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.green)
                    .controlSize(.large)
                    .disabled(isRunningSnippet)
                }

                Button {
                    store.copyToClipboard(item.code, label: "Code snippet copied!")
                    copiedRecently = true
                    Task {
                        try? await Task.sleep(for: .seconds(1.6))
                        copiedRecently = false
                    }
                } label: {
                    Label(copiedRecently ? "Copied!" : "Copy Code", systemImage: copiedRecently ? "checkmark" : "doc.on.doc")
                        .font(.subheadline.weight(.semibold))
                }
                .buttonStyle(.borderedProminent)
                .tint(copiedRecently ? .green : .accentColor)
                .controlSize(.large)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Color(nsColor: .controlBackgroundColor))

            Divider()

            if isEditingInline {
                TextEditor(text: $draftCode)
                    .font(.system(size: 13, design: .monospaced))
                    .frame(minHeight: 260)
                    .padding(8)
                    .background(Color(nsColor: .textBackgroundColor))
            } else {
                ScrollView(.horizontal, showsIndicators: true) {
                    HStack(alignment: .top, spacing: 12) {
                        lineNumbersView(for: item.code)
                        Text(SyntaxHighlighter.highlight(item.code, language: item.language))
                            .textSelection(.enabled)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    .padding(14)
                }
                .background(Color(nsColor: .textBackgroundColor))
            }
            if let res = snippetRunResult {
                Divider()
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Label(
                            res.exitCode == 0 ? "\(res.engineLabel) · OK (\(res.durationMs)ms)" : "\(res.engineLabel) · Exit \(res.exitCode)",
                            systemImage: res.exitCode == 0 ? "terminal.fill" : "exclamationmark.triangle.fill"
                        )
                        .font(.caption.weight(.bold))
                        .foregroundStyle(res.exitCode == 0 ? .green : .red)
                        Spacer()
                        Button("Clear") { snippetRunResult = nil }
                            .buttonStyle(.borderless)
                            .font(.caption)
                    }
                    Text(res.combinedOutput)
                        .font(.system(size: 13, design: .monospaced))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(12)
                .background(Color.black.opacity(0.06))
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(Color.secondary.opacity(0.2), lineWidth: 1)
        )
    }

    private var notesSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Notes & Explanation (Markdown)", systemImage: "doc.richtext")
                .font(.headline)

            if isEditingInline {
                TextEditor(text: $draftNotes)
                    .font(.system(.body, design: .monospaced))
                    .frame(minHeight: 140)
                    .padding(8)
                    .background(Color(nsColor: .textBackgroundColor))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(Color.secondary.opacity(0.2), lineWidth: 1)
                    )
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Array(item.notesMarkdown.components(separatedBy: "\n").enumerated()), id: \.offset) { _, line in
                        markdownLineView(line)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
                .background(Color(nsColor: .controlBackgroundColor))
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .stroke(Color.secondary.opacity(0.18), lineWidth: 1)
                )
            }
        }
    }

    @ViewBuilder
    private func markdownLineView(_ line: String) -> some View {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty {
            Spacer().frame(height: 4)
        } else if trimmed.hasPrefix("### ") {
            Text(inlineMarkdown(String(trimmed.dropFirst(4))))
                .font(.headline)
                .padding(.top, 4)
        } else if trimmed.hasPrefix("## ") {
            Text(inlineMarkdown(String(trimmed.dropFirst(3))))
                .font(.title3.bold())
                .padding(.top, 6)
        } else if trimmed.hasPrefix("# ") {
            Text(inlineMarkdown(String(trimmed.dropFirst(2))))
                .font(.title2.bold())
                .padding(.top, 6)
        } else if trimmed.hasPrefix("- ") || trimmed.hasPrefix("* ") {
            HStack(alignment: .top, spacing: 6) {
                Text("•")
                    .foregroundStyle(.secondary)
                Text(inlineMarkdown(String(trimmed.dropFirst(2))))
                    .textSelection(.enabled)
            }
        } else {
            Text(inlineMarkdown(trimmed))
                .textSelection(.enabled)
        }
    }

    private func inlineMarkdown(_ text: String) -> AttributedString {
        (try? AttributedString(markdown: text)) ?? AttributedString(text)
    }

    private func lineNumbersView(for code: String) -> some View {
        let count = max(1, code.components(separatedBy: "\n").count)
        let numbers = (1...count).map(String.init).joined(separator: "\n")
        return Text(numbers)
            .font(.system(size: 13, design: .monospaced))
            .foregroundStyle(.tertiary)
            .multilineTextAlignment(.trailing)
    }
}

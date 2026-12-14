import SwiftUI

struct ItemEditorSheet: View {
    @Environment(DocStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let existingItem: DocItem?
    let presetKind: DocItemKind
    let presetURL: String?
    let presetTitle: String?

    @State private var title: String
    @State private var subtitle: String
    @State private var kind: DocItemKind
    @State private var category: DocCategory
    @State private var urlString: String
    @State private var language: String
    @State private var code: String
    @State private var notesMarkdown: String
    @State private var tagsText: String
    @State private var isFavorite: Bool

    init(
        existingItem: DocItem? = nil,
        presetKind: DocItemKind = .note,
        presetURL: String? = nil,
        presetTitle: String? = nil
    ) {
        self.existingItem = existingItem
        self.presetKind = presetKind
        self.presetURL = presetURL
        self.presetTitle = presetTitle

        _title = State(initialValue: existingItem?.title ?? presetTitle ?? "")
        _subtitle = State(initialValue: existingItem?.subtitle ?? "")
        _kind = State(initialValue: existingItem?.kind ?? (presetURL != nil ? .url : presetKind))
        _category = State(initialValue: existingItem?.category ?? .swift)
        _urlString = State(initialValue: existingItem?.urlString ?? presetURL ?? "")
        _language = State(initialValue: existingItem?.language ?? "swift")
        _code = State(initialValue: existingItem?.code ?? "")
        _notesMarkdown = State(initialValue: existingItem?.notesMarkdown ?? "")
        _tagsText = State(initialValue: existingItem?.tags.joined(separator: ", ") ?? "")
        _isFavorite = State(initialValue: existingItem?.isFavorite ?? false)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(existingItem == nil ? "New Documentation / Snippet" : "Edit Item")
                    .font(.headline)
                Spacer()
                Button("Cancel") { dismiss() }
                    .buttonStyle(AegisSecondaryButtonStyle())
                    .keyboardShortcut(.cancelAction)
                Button(existingItem == nil ? "Add" : "Save") {
                    saveItem()
                }
                .buttonStyle(AegisPrimaryButtonStyle())
                .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .keyboardShortcut(.defaultAction)
            }
            .padding(16)
            .background(.bar)

            Divider()

            Form {
                Section("Basic Info") {
                    HStack(spacing: 6) {
                        ForEach(DocItemKind.allCases) { k in
                            AegisFilterPillButton(title: k.shortLabel, isSelected: kind == k) {
                                kind = k
                            }
                        }
                    }

                    TextField("Title (e.g., SwiftUI NavigationStack Guide)", text: $title)
                    TextField("Short Subtitle / Description", text: $subtitle)

                    HStack {
                        Picker("Category", selection: $category) {
                            ForEach(DocCategory.allCases) { c in
                                Label(c.rawValue, systemImage: c.systemImage).tag(c)
                            }
                        }
                        .onChange(of: category) { _, newCat in
                            if existingItem == nil {
                                language = newCat.defaultLanguage
                            }
                        }

                        Toggle("Favorite", isOn: $isFavorite)
                            .toggleStyle(.checkbox)
                    }

                    TextField("Tags (comma separated, e.g., swift, tutorial, async)", text: $tagsText)
                }

                Section(kind == .url ? "Tutorial / Documentation URL (Apple, Android, Medium, YouTube...)" : "Optional Reference URL") {
                    HStack(spacing: 8) {
                        TextField("https://medium.com/... or https://developer.apple.com/...", text: $urlString)
                            .font(.system(.body, design: .monospaced))
                        Button("Auto-Title") {
                            fetchPageTitle()
                        }
                        .buttonStyle(AegisSecondaryButtonStyle())
                        .disabled(urlString.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }

                if kind == .snippet || kind == .cheatSheet {
                    Section("Code Snippet") {
                        Picker("Syntax Language", selection: $language) {
                            ForEach(SyntaxHighlighter.supportedLanguages, id: \.self) { lang in
                                Text(lang).tag(lang)
                            }
                        }
                        TextEditor(text: $code)
                            .font(.system(size: 13, design: .monospaced))
                            .frame(minHeight: 160)
                    }
                }

                Section("Markdown Notes") {
                    TextEditor(text: $notesMarkdown)
                        .font(.system(.body, design: .monospaced))
                        .frame(minHeight: 90)
                }
            }
            .formStyle(.grouped)
        }
        .frame(width: 580, height: 640)
    }

    private func saveItem() {
        let parsedTags = tagsText
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        let cleanURL = urlString.trimmingCharacters(in: .whitespacesAndNewlines)

        if var updated = existingItem {
            updated.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
            updated.subtitle = subtitle.trimmingCharacters(in: .whitespacesAndNewlines)
            updated.kind = kind
            updated.category = category
            updated.urlString = cleanURL.isEmpty ? nil : cleanURL
            updated.language = language
            updated.code = code
            updated.notesMarkdown = notesMarkdown
            updated.tags = parsedTags
            updated.isFavorite = isFavorite
            store.update(updated)
        } else {
            let newItem = DocItem(
                title: title.trimmingCharacters(in: .whitespacesAndNewlines),
                subtitle: subtitle.trimmingCharacters(in: .whitespacesAndNewlines),
                kind: kind,
                category: category,
                urlString: cleanURL.isEmpty ? nil : cleanURL,
                code: code,
                language: language,
                notesMarkdown: notesMarkdown,
                tags: parsedTags,
                isFavorite: isFavorite
            )
            store.add(newItem)
        }
        dismiss()
    }

    private func fetchPageTitle() {
        let raw = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: raw.contains("://") ? raw : "https://\(raw)") else { return }
        Task {
            do {
                let (data, _) = try await URLSession.shared.data(from: url)
                let html = String(decoding: data.prefix(65536), as: UTF8.self)
                if let regex = try? NSRegularExpression(pattern: "(?is)<title[^>]*>(.*?)</title>"),
                   let match = regex.firstMatch(in: html, range: NSRange(html.startIndex..., in: html)),
                   let range = Range(match.range(at: 1), in: html) {
                    let extracted = String(html[range])
                        .replacingOccurrences(of: "&amp;", with: "&")
                        .replacingOccurrences(of: "&quot;", with: "\"")
                        .replacingOccurrences(of: "&#39;", with: "'")
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                    if !extracted.isEmpty {
                        await MainActor.run {
                            self.title = extracted
                        }
                    }
                }
            } catch {}
        }
    }
}

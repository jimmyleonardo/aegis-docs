import SwiftUI

struct AskLibraryView: View {
    @Environment(DocStore.self) private var store
    @Bindable private var kos = KnowledgeOS.shared
    var onOpenDoc: (DocItem) -> Void

    @State private var input = ""
    @FocusState private var isInputFocused: Bool

    private let suggestions = [
        "How is this project structured?",
        "What changed recently in the API docs?",
        "Show me a code example for authentication",
        "Which docs explain the MCP setup?"
    ]

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Ask Library").font(.system(size: 18, weight: .bold))
                    Text("Answers come only from your docs, linked repos and notes, always with sources.")
                        .font(.system(size: 12)).foregroundStyle(.secondary)
                }
                Spacer()
                if kos.isIndexing {
                    ProgressView(value: kos.indexProgress).frame(width: 90).controlSize(.small)
                    Text("Indexing").font(.caption).foregroundStyle(.secondary)
                } else {
                    KOSPill(text: "\(kos.index?.chunks.count ?? 0) chunks · \(kos.embeddingProvider.rawValue)", tint: .blue, icon: "cylinder.split.1x2")
                }
                if !kos.askMessages.isEmpty {
                    Button { kos.askMessages.removeAll() } label: { Image(systemName: "square.and.pencil") }
                        .help("New conversation")
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 14)
            Divider().opacity(0.5)

            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        if kos.askMessages.isEmpty {
                            emptyState
                        }
                        ForEach(kos.askMessages) { msg in
                            messageView(msg).id(msg.id)
                        }
                        if kos.isAsking {
                            HStack(spacing: 8) {
                                ProgressView().controlSize(.small)
                                Text("Searching your library…").font(.callout).foregroundStyle(.secondary)
                            }
                            .id("thinking")
                        }
                    }
                    .padding(24)
                    .frame(maxWidth: 820, alignment: .leading)
                    .frame(maxWidth: .infinity)
                }
                .onChange(of: kos.askMessages.count) { _, _ in
                    withAnimation { proxy.scrollTo(kos.askMessages.last?.id, anchor: .bottom) }
                }
            }

            Divider().opacity(0.5)
            HStack(spacing: 10) {
                TextField("Ask about your docs, code, tasks…", text: $input, axis: .vertical)
                    .textFieldStyle(.plain)
                    .font(.system(size: 14))
                    .lineLimit(1...5)
                    .focused($isInputFocused)
                    .onSubmit(send)
                Button(action: send) {
                    Image(systemName: "arrow.up.circle.fill").font(.system(size: 24))
                        .foregroundStyle(input.trimmingCharacters(in: .whitespaces).isEmpty ? Color.secondary : AegisDS.accent)
                }
                .buttonStyle(.plain)
                .disabled(kos.isAsking || input.trimmingCharacters(in: .whitespaces).isEmpty)
                .keyboardShortcut(.return, modifiers: .command)
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color(nsColor: .controlBackgroundColor)))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.primary.opacity(0.08)))
            .padding(.horizontal, 24)
            .padding(.vertical, 14)
            .frame(maxWidth: 868)
        }
        .onAppear { isInputFocused = true }
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 14) {
            Image(systemName: "sparkles").font(.system(size: 30)).foregroundStyle(AegisDS.accent)
            Text("What do you want to know?").font(.system(size: 20, weight: .semibold))
            Text("Your library is searched by meaning, not just keywords. Good answers can be saved as new docs, so the library keeps learning.")
                .font(.callout).foregroundStyle(.secondary)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 240), spacing: 10)], spacing: 10) {
                ForEach(suggestions, id: \.self) { s in
                    Button {
                        input = s
                        send()
                    } label: {
                        Text(s).font(.system(size: 12.5)).lineLimit(2)
                            .frame(maxWidth: .infinity, minHeight: 34, alignment: .leading)
                            .padding(12)
                            .background(RoundedRectangle(cornerRadius: 10).fill(Color(nsColor: .controlBackgroundColor)))
                            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.primary.opacity(0.07)))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.top, 30)
    }

    @ViewBuilder
    private func messageView(_ msg: AskMessage) -> some View {
        if msg.isUser {
            HStack {
                Spacer(minLength: 80)
                Text(msg.text)
                    .font(.system(size: 13.5))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14).padding(.vertical, 9)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(AegisDS.accent))
                    .textSelection(.enabled)
            }
        } else {
            VStack(alignment: .leading, spacing: 10) {
                Text(LocalizedStringKey(msg.text))
                    .font(.system(size: 13.5))
                    .lineSpacing(3)
                    .textSelection(.enabled)
                if !msg.citations.isEmpty {
                    FlowChips(hits: msg.citations) { hit in openCitation(hit) }
                }
                HStack(spacing: 12) {
                    Button { kos.saveAnswerAsDoc(msg) } label: { Label("Save as doc", systemImage: "square.and.arrow.down") }
                    Button {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(msg.text, forType: .string)
                    } label: { Label("Copy", systemImage: "doc.on.doc") }
                }
                .buttonStyle(.borderless)
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color(nsColor: .controlBackgroundColor)))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.primary.opacity(0.07)))
        }
    }

    private func openCitation(_ hit: KnowledgeSearchHit) {
        if let id = hit.chunk.docID, let doc = store.items.first(where: { $0.id == id }) {
            onOpenDoc(doc)
        } else if let path = hit.chunk.sourcePath {
            NSWorkspace.shared.open(URL(fileURLWithPath: path))
        }
    }

    private func send() {
        let q = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty, !kos.isAsking else { return }
        input = ""
        Task { await kos.ask(q) }
    }
}

private struct FlowChips: View {
    let hits: [KnowledgeSearchHit]
    let onTap: (KnowledgeSearchHit) -> Void

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 200), spacing: 6, alignment: .leading)], alignment: .leading, spacing: 6) {
            ForEach(Array(hits.enumerated()), id: \.element.id) { i, hit in
                Button { onTap(hit) } label: {
                    HStack(spacing: 5) {
                        Text("\(i + 1)").font(.system(size: 10, weight: .bold)).foregroundStyle(.white)
                            .frame(width: 16, height: 16).background(Circle().fill(AegisDS.accent))
                        VStack(alignment: .leading, spacing: 0) {
                            Text(hit.chunk.title).font(.system(size: 11.5, weight: .medium)).lineLimit(1)
                            if !hit.chunk.heading.isEmpty {
                                Text(hit.chunk.heading).font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(1)
                            }
                        }
                        Spacer(minLength: 0)
                        Text("\(Int(hit.score * 100))%").font(.system(size: 10, design: .monospaced)).foregroundStyle(.tertiary)
                    }
                    .padding(.horizontal, 8).padding(.vertical, 5)
                    .background(RoundedRectangle(cornerRadius: 8).fill(AegisDS.accent.opacity(0.08)))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(String(hit.chunk.text.prefix(300)))
            }
        }
    }
}

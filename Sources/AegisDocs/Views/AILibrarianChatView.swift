import SwiftUI

/// Noura-inspired calm right-side AI Librarian chat co-pilot with BYOK/Ollama & Approve/Reject edit cards.
struct AILibrarianChatView: View {
    @Environment(DocStore.self) private var store
    @Bindable var librarian: AILibrarianService
    let onClose: () -> Void

    @State private var inputText: String = ""

    private var activeDoc: DocItem? {
        guard let itemID = store.activeTab?.itemID else { return nil }
        return store.items.first(where: { $0.id == itemID })
    }

    var body: some View {
        VStack(spacing: 0) {
            // Calm Header
            HStack(spacing: 8) {
                Image(systemName: "sparkles")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(AegisDS.accent)
                VStack(alignment: .leading, spacing: 1) {
                    Text("AI Librarian")
                        .font(.system(size: 13.5, weight: .bold))
                    Text("\(librarian.provider.rawValue) • \(librarian.modelName)")
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                if !librarian.messages.isEmpty {
                    Button {
                        librarian.messages.removeAll()
                    } label: {
                        Image(systemName: "trash")
                            .font(.caption)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .help("Clear Chat")
                }
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.caption.bold())
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 14)
            .frame(height: 52)
            .background(.bar)

            Divider().opacity(0.45)

            // Messages Area
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        if librarian.messages.isEmpty {
                            emptyChatSuggestions
                        } else {
                            ForEach(Array(librarian.messages.enumerated()), id: \.element.id) { idx, msg in
                                messageBubble(msg, index: idx)
                                    .id(msg.id)
                            }
                        }

                        if librarian.isThinking {
                            HStack(spacing: 8) {
                                ProgressView().controlSize(.small)
                                Text("Reading library context...")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.top, 4)
                        }
                    }
                    .padding(14)
                }
                .onChange(of: librarian.messages.count) { _, _ in
                    if let lastID = librarian.messages.last?.id {
                        withAnimation { proxy.scrollTo(lastID, anchor: .bottom) }
                    }
                }
            }

            Divider().opacity(0.45)

            // Composer
            VStack(alignment: .leading, spacing: 6) {
                if let doc = activeDoc {
                    HStack(spacing: 5) {
                        Image(systemName: "doc.text")
                            .font(.caption2)
                            .foregroundStyle(AegisDS.accent)
                        Text("Focused on: \(doc.title)")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }

                HStack(spacing: 8) {
                    TextField("Ask your library or draft a note...", text: $inputText, axis: .vertical)
                        .textFieldStyle(.plain)
                        .font(.callout)
                        .lineLimit(1...4)
                        .onSubmit { sendPrompt() }

                    Button {
                        sendPrompt()
                    } label: {
                        Image(systemName: "arrow.up.circle.fill")
                            .font(.system(size: 22))
                            .foregroundStyle(inputText.trimmingCharacters(in: .whitespaces).isEmpty ? Color.secondary.opacity(0.4) : AegisDS.accent)
                    }
                    .buttonStyle(.plain)
                    .disabled(inputText.trimmingCharacters(in: .whitespaces).isEmpty || librarian.isThinking)
                }
                .padding(10)
                .background(AegisDS.subtleFill)
                .clipShape(RoundedRectangle(cornerRadius: AegisDS.controlRadius))
            }
            .padding(12)
        }
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private var emptyChatSuggestions: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Ask anything across your notes, snippets & blueprints. Every file edit asks for your approval first.")
                .font(.caption)
                .foregroundStyle(.secondary)

            VStack(alignment: .leading, spacing: 6) {
                quickPromptChip("Summarize the key themes in my Library")
                quickPromptChip("Suggest improvements or missing links for this note")
                quickPromptChip("Draft a new architecture note with a Mermaid diagram")
            }
        }
        .padding(.top, 8)
    }

    private func quickPromptChip(_ text: String) -> some View {
        Button {
            inputText = text
            sendPrompt()
        } label: {
            Text(text)
                .font(.caption.weight(.medium))
                .multilineTextAlignment(.leading)
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(AegisDS.cardFill)
                .clipShape(RoundedRectangle(cornerRadius: AegisDS.controlRadius))
                .overlay(RoundedRectangle(cornerRadius: AegisDS.controlRadius).stroke(AegisDS.cardBorder, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func messageBubble(_ msg: LibrarianMessage, index: Int) -> some View {
        VStack(alignment: msg.isUser ? .trailing : .leading, spacing: 6) {
            Text(msg.text)
                .font(.callout)
                .textSelection(.enabled)
                .padding(10)
                .background(msg.isUser ? AegisDS.accent.opacity(0.16) : AegisDS.cardFill)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(msg.isUser ? AegisDS.accent.opacity(0.28) : AegisDS.cardBorder, lineWidth: 1))

            if !msg.citedDocTitles.isEmpty {
                Text("Sources: \(msg.citedDocTitles.prefix(4).joined(separator: ", "))")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }

            // Noura-style Diff / Edit Approval Gate!
            if let proposal = msg.proposedEdit {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 6) {
                        Image(systemName: proposal.targetDocID == nil ? "doc.badge.plus" : "pencil.circle")
                            .foregroundStyle(AegisDS.accent)
                        Text(proposal.targetDocID == nil ? "Propose New Note: \(proposal.title)" : "Propose Update: \(proposal.title)")
                            .font(.caption.weight(.semibold))
                            .lineLimit(1)
                    }
                    Text(proposal.proposedMarkdown.prefix(240) + (proposal.proposedMarkdown.count > 240 ? "…" : ""))
                        .font(.caption2.monospaced())
                        .foregroundStyle(.secondary)
                        .lineLimit(5)

                    if proposal.status == .pending {
                        HStack(spacing: 8) {
                            Button("Approve & Apply") {
                                applyProposal(proposal, at: index)
                            }
                            .buttonStyle(AegisPrimaryButtonStyle())

                            Button("Reject") {
                                librarian.messages[index].proposedEdit?.status = .rejected
                            }
                            .buttonStyle(AegisSecondaryButtonStyle())
                        }
                    } else {
                        Label(
                            proposal.status == .approved ? "Applied to Library" : "Rejected",
                            systemImage: proposal.status == .approved ? "checkmark.circle.fill" : "xmark.circle"
                        )
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(proposal.status == .approved ? .green : .secondary)
                    }
                }
                .padding(12)
                .background(AegisDS.accent.opacity(0.06))
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(AegisDS.accent.opacity(0.32), lineWidth: 1))
            }
        }
        .frame(maxWidth: .infinity, alignment: msg.isUser ? .trailing : .leading)
    }

    private func sendPrompt() {
        let q = inputText
        inputText = ""
        Task {
            await librarian.send(prompt: q, store: store, activeDoc: activeDoc)
        }
    }

    private func applyProposal(_ proposal: ProposedDocEdit, at index: Int) {
        if let targetID = proposal.targetDocID,
           var existing = store.items.first(where: { $0.id == targetID }) {
            existing.notesMarkdown = proposal.proposedMarkdown
            existing.updatedAt = Date()
            store.update(existing)
            store.openInTab(existing)
            store.showToast("Applied AI update to '\(existing.title)'")
        } else {
            let newDoc = DocItem(
                title: proposal.title,
                subtitle: "Drafted with AI Librarian",
                kind: .note,
                category: .other,
                notesMarkdown: proposal.proposedMarkdown,
                tags: ["ai-draft"],
                docStatus: .draft
            )
            store.items.insert(newDoc, at: 0)
            store.save()
            store.graphRevision += 1
            store.openInTab(newDoc)
            store.showToast("Created '\(newDoc.title)'")
        }
        librarian.messages[index].proposedEdit?.status = .approved
    }
}

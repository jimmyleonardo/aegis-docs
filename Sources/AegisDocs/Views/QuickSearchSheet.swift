import SwiftUI

struct QuickSearchSheet: View {
    @Environment(DocStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var query = ""
    @State private var selectedIndex = 0
    @FocusState private var isSearchFocused: Bool

    private var results: [DocItem] {
        Array(store.search(query: query).prefix(20))
    }

    private var looksLikeDirectURL: Bool {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.hasPrefix("http://") || trimmed.hasPrefix("https://") ||
            (trimmed.contains(".") && !trimmed.contains(" ") && trimmed.count > 4)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .font(.title3)
                    .foregroundStyle(.secondary)
                TextField("Search Swift, Android, snippets, tags, or type a URL...", text: $query)
                    .textFieldStyle(.plain)
                    .font(.title3)
                    .focused($isSearchFocused)
                    .onSubmit {
                        openSelected()
                    }
                if !query.isEmpty {
                    Button {
                        query = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.borderless)
                }
                Text("ESC")
                    .font(.caption2.monospaced())
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.secondary.opacity(0.15))
                    .clipShape(RoundedRectangle(cornerRadius: 4))
            }
            .padding(14)

            Divider()

            if looksLikeDirectURL {
                Button {
                    let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
                    let fullURL = trimmed.contains("://") ? trimmed : "https://\(trimmed)"
                    store.openURLInNewTab(title: trimmed, urlString: fullURL)
                    dismiss()
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "arrow.up.right.square.fill")
                            .foregroundStyle(.blue)
                        Text("Open URL in new tab: **\(query)**")
                        Spacer()
                        Text("↵")
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(Color.accentColor.opacity(0.1))
                }
                .buttonStyle(.plain)
                Divider()
            }

            if results.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "doc.text.magnifyingglass")
                        .font(.largeTitle)
                        .foregroundStyle(.secondary)
                    Text("No matching docs or snippets")
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 2) {
                            ForEach(Array(results.enumerated()), id: \.element.id) { idx, item in
                                quickSearchRow(item: item, isSelected: idx == selectedIndex)
                                    .id(idx)
                                    .onTapGesture {
                                        store.openInTab(item)
                                        dismiss()
                                    }
                            }
                        }
                        .padding(8)
                    }
                    .onChange(of: selectedIndex) { _, newIdx in
                        withAnimation(.easeOut(duration: 0.1)) {
                            proxy.scrollTo(newIdx, anchor: .center)
                        }
                    }
                }
            }

            Divider()
            HStack {
                Text("↑↓ Navigate   ↵ Open   ⌘⇧D Global Shortcut")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Text("\(results.count) results")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(.bar)
        }
        .frame(width: 620, height: 420)
        .onAppear {
            isSearchFocused = true
            selectedIndex = 0
        }
        .onChange(of: query) { _, _ in
            selectedIndex = 0
        }
        .onKeyPress(.upArrow) {
            if selectedIndex > 0 { selectedIndex -= 1 }
            return .handled
        }
        .onKeyPress(.downArrow) {
            if selectedIndex < results.count - 1 { selectedIndex += 1 }
            return .handled
        }
        .onKeyPress(.escape) {
            dismiss()
            return .handled
        }
    }

    private func quickSearchRow(item: DocItem, isSelected: Bool) -> some View {
        HStack(spacing: 10) {
            Image(systemName: item.category.systemImage)
                .frame(width: 24, height: 24)
                .foregroundStyle(isSelected ? .white : item.category.accentColor)
                .background(
                    RoundedRectangle(cornerRadius: 6)
                        .fill(isSelected ? Color.white.opacity(0.2) : item.category.accentColor.opacity(0.14))
                )

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(item.title)
                        .font(.body.weight(.medium))
                        .lineLimit(1)
                    if item.isFavorite {
                        Image(systemName: "star.fill")
                            .font(.caption2)
                            .foregroundStyle(.yellow)
                    }
                }
                if !item.subtitle.isEmpty {
                    Text(item.subtitle)
                        .font(.caption)
                        .foregroundStyle(isSelected ? Color.white.opacity(0.85) : Color.secondary)
                        .lineLimit(1)
                }
            }

            Spacer()

            Text(item.kind.shortLabel)
                .font(.caption2.weight(.semibold))
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(isSelected ? Color.white.opacity(0.2) : item.kind.badgeColor.opacity(0.15))
                .foregroundStyle(isSelected ? .white : item.kind.badgeColor)
                .clipShape(Capsule())

            if item.kind != .url {
                Button {
                    store.copyToClipboard(item.code, label: "Copied \"\(item.title)\"")
                    dismiss()
                } label: {
                    Image(systemName: "doc.on.doc")
                        .font(.caption)
                }
                .buttonStyle(.borderless)
                .foregroundStyle(isSelected ? .white : .secondary)
                .help("Quick Copy Snippet")
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(isSelected ? Color.accentColor : Color.clear)
        )
        .foregroundStyle(isSelected ? .white : .primary)
    }

    private func openSelected() {
        if !results.isEmpty, selectedIndex < results.count {
            store.openInTab(results[selectedIndex])
            dismiss()
        } else if looksLikeDirectURL {
            let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
            let fullURL = trimmed.contains("://") ? trimmed : "https://\(trimmed)"
            store.openURLInNewTab(title: trimmed, urlString: fullURL)
            dismiss()
        }
    }
}

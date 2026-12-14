import AppKit
import SwiftUI

struct MenuBarQuickLauncher: View {
    @Environment(DocStore.self) private var store
    @Environment(\.openWindow) private var openWindow
    @State private var query = ""

    private var matches: [DocItem] {
        Array(store.search(query: query).prefix(8))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField("Quick search docs & snippets...", text: $query)
                    .textFieldStyle(.plain)
                if !query.isEmpty {
                    Button {
                        query = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.borderless)
                }
            }
            .padding(8)
            .background(Color(nsColor: .textBackgroundColor))
            .clipShape(RoundedRectangle(cornerRadius: 8))

            Divider()

            if matches.isEmpty {
                Text("No matches found")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 12)
            } else {
                VStack(spacing: 4) {
                    ForEach(matches) { item in
                        HStack(spacing: 8) {
                            Image(systemName: item.category.systemImage)
                                .foregroundStyle(item.category.accentColor)
                                .frame(width: 18)

                            Button {
                                store.openInTab(item)
                                activateMainWindow()
                            } label: {
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(item.title)
                                        .font(.callout.weight(.medium))
                                        .lineLimit(1)
                                    Text(item.category.rawValue + " · " + item.kind.shortLabel)
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .buttonStyle(.plain)

                            if item.kind != .url {
                                Button {
                                    store.copyToClipboard(item.code, label: "Copied \(item.title)")
                                } label: {
                                    Image(systemName: "doc.on.doc")
                                        .font(.caption)
                                }
                                .buttonStyle(.borderless)
                                .help("Copy Snippet")
                            }
                        }
                        .padding(.horizontal, 6)
                        .padding(.vertical, 5)
                        .background(Color.secondary.opacity(0.06))
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                    }
                }
            }

            Divider()

            HStack {
                Button {
                    activateMainWindow()
                } label: {
                    Label("Open AegisDocs", systemImage: "macwindow")
                }
                .buttonStyle(AegisPrimaryButtonStyle())
                .controlSize(.small)

                Spacer()

                Text("⌘⇧D")
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)

                Button("Quit") {
                    NSApp.terminate(nil)
                }
                .buttonStyle(.borderless)
                .controlSize(.small)
            }
        }
        .padding(12)
        .frame(width: 340)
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

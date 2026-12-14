import SwiftUI

struct DocsetCatalogSheet: View {
    @Environment(DocStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var filterText = ""
    @State private var cacheSizeText = ""

    private var filteredPacks: [DocsetPack] {
        let q = filterText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return DocsetCatalog.allPacks }
        return DocsetCatalog.allPacks.filter {
            $0.name.lowercased().contains(q) ||
            $0.subtitle.lowercased().contains(q) ||
            $0.category.rawValue.lowercased().contains(q)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Manage Documentation Sources")
                        .font(.title2.bold())
                    Text("Download or remove curated documentation packs (Swift, Android, Python, Go, Rust, Web, SQL, Docker, and more).")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Done") { dismiss() }
                    .buttonStyle(AegisPrimaryButtonStyle())
                    .controlSize(.large)
                    .keyboardShortcut(.cancelAction)
            }
            .padding(16)
            .background(.bar)

            Divider()

            HStack(spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)
                    TextField("Search packs (Swift, Android, Python, Go, Rust, Flutter, SQL, Docker...)", text: $filterText)
                        .textFieldStyle(.plain)
                        .font(.body)
                }
                .padding(10)
                .background(Color(nsColor: .textBackgroundColor))
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(Color.secondary.opacity(0.25), lineWidth: 1)
                )

                Button {
                    store.linkLocalFolderViaPanel()
                } label: {
                    Label("Link Local Folder", systemImage: "folder.badge.plus")
                }
                .buttonStyle(AegisSecondaryButtonStyle())
                .controlSize(.large)

                Button {
                    dismiss()
                    store.newItemPresetURL = nil
                    store.newItemPresetTitle = nil
                    store.isPresentingNewItemSheet = true
                } label: {
                    Label("Add Custom URL", systemImage: "plus.circle.fill")
                }
                .buttonStyle(AegisSecondaryButtonStyle())
                .controlSize(.large)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)

            List {
                if !store.localFolders.isEmpty {
                    Section("Linked Local Project Folders (Markdown / OpenAPI — Queryable via MCP)") {
                        ForEach(store.localFolders) { folder in
                            HStack(spacing: 12) {
                                Image(systemName: "folder.fill")
                                    .font(.title2)
                                    .foregroundStyle(.teal)
                                    .frame(width: 40, height: 40)
                                    .background(Color.teal.opacity(0.14))
                                    .clipShape(RoundedRectangle(cornerRadius: 9))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(folder.name).font(.headline)
                                    Text(folder.path).font(.caption.monospaced()).foregroundStyle(.secondary).lineLimit(1)
                                }
                                Spacer()
                                Button(role: .destructive) {
                                    store.removeLocalFolder(folder)
                                } label: {
                                    Label("Unlink", systemImage: "trash")
                                }
                                .buttonStyle(AegisSecondaryButtonStyle())
                                .tint(.red)
                                .controlSize(.regular)
                            }
                            .padding(.vertical, 4)
                        }
                    }
                }

                Section("Online Documentation Packs (\(filteredPacks.count))") {
                    ForEach(filteredPacks) { pack in
                        let installed = store.isPackInstalled(pack)
                        let installedCount = store.installedCount(in: pack)
                        HStack(spacing: 14) {
                            Image(systemName: pack.category.systemImage)
                                .font(.title2)
                                .foregroundStyle(pack.category.accentColor)
                                .frame(width: 44, height: 44)
                                .background(pack.category.accentColor.opacity(0.14))
                                .clipShape(RoundedRectangle(cornerRadius: 10))

                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: 8) {
                                    Text(pack.name)
                                        .font(.headline)
                                    Text("\(pack.items.count) docs")
                                        .font(.caption.weight(.medium))
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 2)
                                        .background(Color.secondary.opacity(0.14))
                                        .clipShape(Capsule())
                                    if installed {
                                        Label("Installed", systemImage: "checkmark.circle.fill")
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(.green)
                                    }
                                }
                                Text(pack.subtitle)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(2)
                            }

                            Spacer()

                            HStack(spacing: 8) {
                                if !installed {
                                    Button {
                                        store.installPack(pack)
                                    } label: {
                                        Label("Download", systemImage: "arrow.down.circle.fill")
                                    }
                                    .buttonStyle(AegisPrimaryButtonStyle())
                                    .controlSize(.large)
                                }
                                if installedCount > 0 {
                                    Button(role: .destructive) {
                                        store.uninstallPack(pack)
                                    } label: {
                                        Label("Remove", systemImage: "trash")
                                    }
                                    .buttonStyle(AegisSecondaryButtonStyle())
                                    .tint(.red)
                                    .controlSize(.large)
                                }
                            }
                        }
                        .padding(.vertical, 6)
                    }
                }
            }
            .listStyle(.inset)

            Divider()

            // Cache Management Bar
            HStack(spacing: 12) {
                Image(systemName: "internaldrive")
                    .font(.title3)
                    .foregroundStyle(.secondary)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Offline & Browser Cache")
                        .font(.subheadline.weight(.semibold))
                    Text("Offline archives: \(cacheSizeText) (+ WebView cookies & disk cache)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button(role: .destructive) {
                    store.clearAllCache()
                    refreshCacheSize()
                } label: {
                    Label("Clear All Cache", systemImage: "trash.fill")
                }
                .buttonStyle(AegisSecondaryButtonStyle())
                .tint(.red)
                .controlSize(.large)
            }
            .padding(14)
            .background(.bar)
        }
        .frame(width: 720, height: 580)
        .onAppear {
            refreshCacheSize()
        }
    }

    private func refreshCacheSize() {
        cacheSizeText = store.offlineCacheSizeFormatted()
    }
}

import SwiftUI

struct MCPSetupSheet: View {
    @Environment(DocStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var showManualConfig = false
    @State private var errorMessage: String?

    private var manager: MCPClientManager { store.mcpManager }

    private var mcpJSONConfig: String {
        """
        {
          "mcpServers": {
            "aegisdocs": {
              "command": "\(manager.mcpBinaryPath)",
              "args": []
            }
          }
        }
        """
    }

    private var examplePrompt: String {
        "Use aegisdocs MCP to create a step-by-step learning path titled \"SwiftUI from Zero to First App\" with 6 lessons including Markdown explanations, Swift code examples, practice exercises, and official Apple documentation links."
    }

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack(spacing: 12) {
                Image(systemName: "cpu.fill")
                    .font(.title2)
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .background(Color.purple.gradient)
                    .clipShape(RoundedRectangle(cornerRadius: 10))

                VStack(alignment: .leading, spacing: 2) {
                    Text("AegisDocs MCP Integration")
                        .font(.title2.bold())
                    Text("Connect or remove AegisDocs MCP (`aegisdocs`) in one click — just like AegisCeptor.")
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

            if let errorMessage {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                    Text(errorMessage)
                        .font(.subheadline)
                    Spacer()
                    Button("Dismiss") { self.errorMessage = nil }
                        .buttonStyle(.borderless)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(Color.orange.opacity(0.12))
            }

            // Quick Actions Bar
            HStack(spacing: 10) {
                Text("\(manager.connectedClientIDs.count) Connected")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(manager.connectedClientIDs.isEmpty ? Color.secondary : Color.green)

                Spacer()

                Button {
                    let count = manager.connectAllDetected()
                    store.showToast(count > 0 ? "Connected AegisDocs MCP to \(count) client(s)" : "All detected clients are already connected")
                } label: {
                    Label("Connect All Detected", systemImage: "bolt.fill")
                }
                .buttonStyle(AegisPrimaryButtonStyle())
                .tint(.purple)
                .controlSize(.large)

                if !manager.connectedClientIDs.isEmpty {
                    Button(role: .destructive) {
                        let count = manager.removeAll()
                        store.showToast("Removed AegisDocs MCP from \(count) client(s)")
                    } label: {
                        Label("Remove All", systemImage: "trash")
                    }
                    .buttonStyle(AegisSecondaryButtonStyle())
                    .tint(.red)
                    .controlSize(.large)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)

            Divider()

            // Client List
            ScrollView {
                VStack(spacing: 10) {
                    ForEach(manager.clients) { client in
                        clientRow(client)
                    }

                    // Example Prompt Box
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Label("Try Asking Your AI After Connecting", systemImage: "sparkles")
                                .font(.headline)
                            Spacer()
                            Button {
                                store.copyToClipboard(examplePrompt, label: "Example prompt copied!")
                            } label: {
                                Label("Copy Prompt", systemImage: "doc.on.doc")
                            }
                            .buttonStyle(AegisSecondaryButtonStyle())
                            .controlSize(.regular)
                        }

                        Text(examplePrompt)
                            .font(.subheadline)
                            .textSelection(.enabled)
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color.purple.opacity(0.08))
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                    .padding(.top, 8)

                    // Optional Manual JSON & Tools Disclosure
                    DisclosureGroup("Manual JSON Config & Available Tools (14)", isExpanded: $showManualConfig) {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack {
                                Text("Binary: \(manager.mcpBinaryPath)")
                                    .font(.caption.monospaced())
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                Spacer()
                                Button {
                                    store.copyToClipboard(mcpJSONConfig, label: "MCP JSON copied!")
                                } label: {
                                    Label("Copy JSON", systemImage: "doc.on.doc")
                                }
                                .buttonStyle(AegisSecondaryButtonStyle())
                                .controlSize(.small)
                            }

                            Text(mcpJSONConfig)
                                .font(.system(size: 12, design: .monospaced))
                                .textSelection(.enabled)
                                .padding(10)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(Color(nsColor: .textBackgroundColor))
                                .clipShape(RoundedRectangle(cornerRadius: 8))

                            VStack(alignment: .leading, spacing: 4) {
                                toolRow("search_knowledge", "Unified full-text search across docs, snippets, courses & local files")
                                toolRow("get_doc", "Get full code, Markdown notes & metadata for a doc item")
                                toolRow("fetch_doc_page", "Read clean text/code from a doc URL or offline .webarchive cache")
                                toolRow("list_local_folders", "List linked local project documentation folders")
                                toolRow("search_local_docs", "Search Markdown/OpenAPI/YAML/JSON files in linked local folders")
                                toolRow("read_local_doc", "Read full contents of a file inside a linked local folder")
                                toolRow("create_learning_path", "Create a step-by-step course folder with lessons")
                                toolRow("add_lesson", "Append a new lesson step to an existing course")
                                toolRow("list_learning_paths", "List all learning paths and progress")
                                toolRow("get_learning_path", "Read all lesson content for a course")
                                toolRow("mark_lesson_completed", "Mark a lesson step as completed")
                                toolRow("delete_learning_path", "Delete a learning path folder")
                                toolRow("list_docs", "Search or list saved documentation & snippets")
                                toolRow("add_doc_item", "Add a tutorial URL, code snippet, or cheat sheet")
                                toolRow("delete_doc_item", "Delete a documentation item")
                            }
                        }
                        .padding(.top, 8)
                    }
                    .padding(12)
                    .background(Color(nsColor: .controlBackgroundColor))
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                }
                .padding(16)
            }
        }
        .frame(width: 680, height: 600)
        .onAppear {
            manager.refreshStatuses()
        }
    }

    private func clientRow(_ client: MCPClientTarget) -> some View {
        let isConnected = manager.connectedClientIDs.contains(client.id)
        let isDetected = client.isConfigDirInstalled

        return HStack(spacing: 14) {
            Image(systemName: client.icon)
                .font(.title2)
                .foregroundStyle(isConnected ? .green : (isDetected ? .purple : .secondary))
                .frame(width: 42, height: 42)
                .background((isConnected ? Color.green : Color.purple).opacity(0.12))
                .clipShape(RoundedRectangle(cornerRadius: 10))

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text(client.name)
                        .font(.headline)
                    if isConnected {
                        Label("Connected", systemImage: "checkmark.circle.fill")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.green)
                    } else if isDetected {
                        Text("Detected")
                            .font(.caption.weight(.medium))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Color.secondary.opacity(0.14))
                            .clipShape(Capsule())
                    } else {
                        Text("Not Installed")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                    }
                }
                Text(client.subtitle)
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer()

            if isConnected {
                Button(role: .destructive) {
                    do {
                        try manager.remove(client)
                        store.showToast("Removed AegisDocs MCP from \(client.name)")
                    } catch {
                        errorMessage = "Failed to remove from \(client.name): \(error.localizedDescription)"
                    }
                } label: {
                    Label("Remove", systemImage: "trash")
                        .frame(minWidth: 96)
                }
                .buttonStyle(AegisSecondaryButtonStyle())
                .tint(.red)
                .controlSize(.large)
            } else {
                Button {
                    do {
                        try manager.connect(client)
                        store.showToast("Connected AegisDocs MCP to \(client.name)! Restart client to reload tools.")
                    } catch {
                        errorMessage = "Failed to connect \(client.name): \(error.localizedDescription)"
                    }
                } label: {
                    Label("Connect", systemImage: "link.badge.plus")
                        .frame(minWidth: 96)
                }
                .buttonStyle(AegisPrimaryButtonStyle())
                .tint(isDetected ? .purple : .secondary)
                .controlSize(.large)
            }
        }
        .padding(12)
        .background(Color(nsColor: .controlBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(isConnected ? Color.green.opacity(0.4) : Color.secondary.opacity(0.18), lineWidth: 1)
        )
    }

    private func toolRow(_ name: String, _ desc: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(name)
                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                .foregroundStyle(.purple)
                .frame(width: 185, alignment: .leading)
            Text(desc)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

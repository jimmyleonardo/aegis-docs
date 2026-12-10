import SwiftUI

struct VersionHistorySheet: View {
    @Environment(DocStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let item: DocItem
    @State private var selectedSnapshotID: UUID?

    var body: some View {
        let history = store.snapshots(for: item.id)
        let activeSnapshot = history.first { $0.id == selectedSnapshotID } ?? history.first

        VStack(spacing: 0) {
            // Header
            HStack(spacing: 12) {
                Image(systemName: "clock.arrow.circlepath")
                    .font(.title3)
                    .foregroundStyle(AegisDS.accent)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Version History")
                        .font(.headline)
                    Text("\(item.title) • \(history.count) saved snapshots")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()

                Button {
                    store.recordManualSnapshot(for: item, source: "Manual")
                    selectedSnapshotID = store.snapshots(for: item.id).first?.id
                    store.showToast("Saved manual snapshot")
                } label: {
                    Label("Save Snapshot", systemImage: "camera")
                }
                .buttonStyle(AegisSecondaryButtonStyle())

                Button("Close") { dismiss() }
                    .buttonStyle(AegisPrimaryButtonStyle())
                    .keyboardShortcut(.cancelAction)
            }
            .padding(.horizontal, 20)
            .frame(height: 60)
            .background(.bar)

            Divider().opacity(0.55)

            if history.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: "clock.arrow.circlepath")
                        .font(.system(size: 38))
                        .foregroundStyle(.secondary)
                    Text("No Snapshots Yet")
                        .font(.title3.bold())
                    Text("AegisDocs automatically saves version snapshots as you edit, or click Save Snapshot above to capture the current state.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 380)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                HSplitView {
                    // Left: Timeline list
                    ScrollView {
                        VStack(spacing: 6) {
                            ForEach(history) { snap in
                                let isSelected = (snap.id == activeSnapshot?.id)
                                Button {
                                    selectedSnapshotID = snap.id
                                } label: {
                                    VStack(alignment: .leading, spacing: 4) {
                                        HStack {
                                            Text(snap.source.uppercased())
                                                .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                                                .padding(.horizontal, 6)
                                                .padding(.vertical, 2)
                                                .background(AegisDS.accent.opacity(0.16))
                                                .foregroundStyle(AegisDS.accent)
                                                .clipShape(Capsule())
                                            Spacer()
                                            Text("\(snap.lineCount) lines")
                                                .font(.caption2.monospaced())
                                                .foregroundStyle(.tertiary)
                                        }
                                        Text(snap.savedAt.formatted(date: .abbreviated, time: .shortened))
                                            .font(.callout.weight(isSelected ? .semibold : .regular))
                                            .foregroundStyle(.primary)
                                        Text(snap.title)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                    }
                                    .padding(12)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(
                                        RoundedRectangle(cornerRadius: AegisDS.controlRadius)
                                            .fill(isSelected ? AegisDS.accent.opacity(0.14) : AegisDS.cardFill)
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: AegisDS.controlRadius)
                                            .stroke(isSelected ? AegisDS.accent.opacity(0.5) : AegisDS.cardBorder, lineWidth: 1)
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(12)
                    }
                    .frame(minWidth: 220, idealWidth: 240, maxWidth: 280)

                    // Right: Snapshot Preview & Restore
                    if let snap = activeSnapshot {
                        VStack(spacing: 0) {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(snap.title)
                                        .font(.headline)
                                    Text("Saved \(snap.savedAt.formatted(date: .abbreviated, time: .standard))")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Button {
                                    store.restoreSnapshot(snap)
                                    dismiss()
                                } label: {
                                    Label("Restore This Version", systemImage: "arrow.uturn.backward")
                                }
                                .buttonStyle(AegisPrimaryButtonStyle())
                            }
                            .padding(.horizontal, 18)
                            .frame(height: 56)
                            .background(.bar)

                            Divider().opacity(0.5)

                            ScrollView {
                                Text(snap.notesMarkdown.isEmpty ? snap.code : snap.notesMarkdown)
                                    .font(.system(size: 13, design: .monospaced))
                                    .textSelection(.enabled)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(20)
                            }
                            .background(Color(nsColor: .textBackgroundColor))
                        }
                    }
                }
            }
        }
        .frame(width: 760, height: 520)
        .onAppear {
            selectedSnapshotID = store.snapshots(for: item.id).first?.id
        }
    }
}

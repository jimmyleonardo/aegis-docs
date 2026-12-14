import SwiftUI

private enum VersionPreviewMode: String, CaseIterable, Identifiable {
    case diff = "Diff vs Current"
    case full = "Full Snapshot"
    var id: String { rawValue }
}

private struct DiffLine: Identifiable {
    enum Kind {
        case unchanged
        case added   // in current, not in snapshot
        case removed // in snapshot, not in current
    }

    let id: Int
    let kind: Kind
    let oldLineNumber: Int?
    let newLineNumber: Int?
    let text: String
}

struct VersionHistorySheet: View {
    @Environment(DocStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let item: DocItem
    @State private var selectedSnapshotID: UUID?
    @State private var previewMode: VersionPreviewMode = .diff

    private var liveItem: DocItem {
        store.items.first(where: { $0.id == item.id }) ?? item
    }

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
                    Text("Version History & Diff")
                        .font(.headline)
                    Text("\(liveItem.title) • \(history.count) saved snapshots")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()

                Button {
                    store.recordManualSnapshot(for: liveItem, source: "Manual")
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
                    Text("AegisDocs automatically saves version snapshots as you edit, before AI Librarian updates, and before restoring. Click Save Snapshot above to capture the current state.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 400)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                HSplitView {
                    // Left: Timeline list
                    ScrollView {
                        VStack(spacing: 6) {
                            ForEach(history) { snap in
                                let isSelected = (snap.id == activeSnapshot?.id)
                                let badgeColor = sourceBadgeColor(snap.source)
                                Button {
                                    selectedSnapshotID = snap.id
                                } label: {
                                    VStack(alignment: .leading, spacing: 5) {
                                        HStack {
                                            Text(snap.source.uppercased())
                                                .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                                                .padding(.horizontal, 6)
                                                .padding(.vertical, 2)
                                                .background(badgeColor.opacity(0.16))
                                                .foregroundStyle(badgeColor)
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
                    .frame(minWidth: 230, idealWidth: 250, maxWidth: 290)

                    // Right: Diff / Full Preview & 1-Click Restore
                    if let snap = activeSnapshot {
                        let snapText = snap.notesMarkdown.isEmpty ? snap.code : snap.notesMarkdown
                        let currentText = liveItem.notesMarkdown.isEmpty ? liveItem.code : liveItem.notesMarkdown
                        let diffLines = computeLineDiff(oldText: snapText, newText: currentText)
                        let addedCount = diffLines.filter { $0.kind == .added }.count
                        let removedCount = diffLines.filter { $0.kind == .removed }.count

                        VStack(spacing: 0) {
                            HStack(spacing: 10) {
                                HStack(spacing: 4) {
                                    ForEach(VersionPreviewMode.allCases) { m in
                                        AegisFilterPillButton(title: m.rawValue, isSelected: previewMode == m) {
                                            previewMode = m
                                        }
                                    }
                                }

                                if addedCount == 0 && removedCount == 0 {
                                    Text("Identical to current")
                                        .font(.caption2.monospaced())
                                        .foregroundStyle(.secondary)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 3)
                                        .background(AegisDS.subtleFill)
                                        .clipShape(Capsule())
                                } else {
                                    HStack(spacing: 6) {
                                        Text("+\(addedCount)")
                                            .font(.caption2.monospaced().bold())
                                            .foregroundStyle(.green)
                                        Text("-\(removedCount)")
                                            .font(.caption2.monospaced().bold())
                                            .foregroundStyle(.red)
                                    }
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(AegisDS.subtleFill)
                                    .clipShape(Capsule())
                                    .help("Changes from this snapshot to your current note")
                                }

                                Spacer()

                                Button {
                                    store.deleteSnapshot(snap)
                                    selectedSnapshotID = store.snapshots(for: item.id).first?.id
                                } label: {
                                    Image(systemName: "trash")
                                }
                                .buttonStyle(AegisIconButtonStyle(isDestructive: true))
                                .help("Delete this snapshot")

                                Button {
                                    store.restoreSnapshot(snap)
                                    dismiss()
                                } label: {
                                    Label("Restore This Version", systemImage: "arrow.uturn.backward")
                                }
                                .buttonStyle(AegisPrimaryButtonStyle())
                            }
                            .padding(.horizontal, 16)
                            .frame(height: 56)
                            .background(.bar)

                            Divider().opacity(0.5)

                            if previewMode == .diff {
                                ScrollView {
                                    LazyVStack(alignment: .leading, spacing: 0) {
                                        if snap.title != liveItem.title {
                                            HStack(spacing: 8) {
                                                Text("TITLE")
                                                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                                                    .foregroundStyle(.orange)
                                                Text("Snapshot: \(snap.title)")
                                                    .font(.caption.monospaced())
                                                    .foregroundStyle(.red)
                                                Text("→")
                                                    .font(.caption)
                                                    .foregroundStyle(.secondary)
                                                Text("Current: \(liveItem.title)")
                                                    .font(.caption.monospaced())
                                                    .foregroundStyle(.green)
                                                Spacer()
                                            }
                                            .padding(.horizontal, 14)
                                            .padding(.vertical, 8)
                                            .background(Color.orange.opacity(0.08))
                                            Divider().opacity(0.4)
                                        }

                                        ForEach(diffLines) { line in
                                            diffRow(line)
                                        }
                                    }
                                    .padding(.vertical, 8)
                                }
                                .background(Color(nsColor: .textBackgroundColor))
                            } else {
                                ScrollView {
                                    Text(snapText)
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
        }
        .frame(width: 860, height: 560)
        .onAppear {
            selectedSnapshotID = store.snapshots(for: item.id).first?.id
        }
    }

    private func sourceBadgeColor(_ source: String) -> Color {
        let lower = source.lowercased()
        if lower.contains("ai") { return .purple }
        if lower.contains("pre-restore") { return .orange }
        if lower.contains("manual") { return .green }
        if lower.contains("import") { return .blue }
        return AegisDS.accent
    }

    private func diffRow(_ line: DiffLine) -> some View {
        let prefix: String
        let bg: Color
        let fg: Color
        switch line.kind {
        case .unchanged:
            prefix = " "
            bg = .clear
            fg = .primary.opacity(0.82)
        case .added:
            prefix = "+"
            bg = Color.green.opacity(0.13)
            fg = .primary
        case .removed:
            prefix = "-"
            bg = Color.red.opacity(0.13)
            fg = .primary
        }

        return HStack(alignment: .top, spacing: 8) {
            Text(line.oldLineNumber.map(String.init) ?? "")
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(.tertiary)
                .frame(width: 34, alignment: .trailing)

            Text(line.newLineNumber.map(String.init) ?? "")
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(.tertiary)
                .frame(width: 34, alignment: .trailing)

            Text(prefix)
                .font(.system(size: 12, weight: .bold, design: .monospaced))
                .foregroundStyle(line.kind == .added ? .green : (line.kind == .removed ? .red : .secondary))
                .frame(width: 12)

            Text(line.text.isEmpty ? " " : line.text)
                .font(.system(size: 12.5, design: .monospaced))
                .foregroundStyle(fg)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 2)
        .background(bg)
    }

    /// Computes a clean line-by-line LCS diff between an older snapshot and the current note.
    private func computeLineDiff(oldText: String, newText: String) -> [DiffLine] {
        let oldLines = oldText.components(separatedBy: "\n")
        let newLines = newText.components(separatedBy: "\n")

        // Guard against huge files for O(n*m) DP table
        if oldLines.count * newLines.count > 250_000 {
            var fallback: [DiffLine] = []
            var idx = 0
            for (i, l) in oldLines.enumerated() {
                fallback.append(DiffLine(id: idx, kind: .removed, oldLineNumber: i + 1, newLineNumber: nil, text: l))
                idx += 1
            }
            for (i, l) in newLines.enumerated() {
                fallback.append(DiffLine(id: idx, kind: .added, oldLineNumber: nil, newLineNumber: i + 1, text: l))
                idx += 1
            }
            return fallback
        }

        let m = oldLines.count
        let n = newLines.count
        var dp = Array(repeating: Array(repeating: 0, count: n + 1), count: m + 1)

        if m > 0 && n > 0 {
            for i in stride(from: m - 1, through: 0, by: -1) {
                for j in stride(from: n - 1, through: 0, by: -1) {
                    if oldLines[i] == newLines[j] {
                        dp[i][j] = dp[i + 1][j + 1] + 1
                    } else {
                        dp[i][j] = max(dp[i + 1][j], dp[i][j + 1])
                    }
                }
            }
        }

        var result: [DiffLine] = []
        var i = 0
        var j = 0
        var idCounter = 0

        while i < m && j < n {
            if oldLines[i] == newLines[j] {
                result.append(DiffLine(id: idCounter, kind: .unchanged, oldLineNumber: i + 1, newLineNumber: j + 1, text: oldLines[i]))
                i += 1
                j += 1
            } else if dp[i + 1][j] >= dp[i][j + 1] {
                result.append(DiffLine(id: idCounter, kind: .removed, oldLineNumber: i + 1, newLineNumber: nil, text: oldLines[i]))
                i += 1
            } else {
                result.append(DiffLine(id: idCounter, kind: .added, oldLineNumber: nil, newLineNumber: j + 1, text: newLines[j]))
                j += 1
            }
            idCounter += 1
        }
        while i < m {
            result.append(DiffLine(id: idCounter, kind: .removed, oldLineNumber: i + 1, newLineNumber: nil, text: oldLines[i]))
            i += 1
            idCounter += 1
        }
        while j < n {
            result.append(DiffLine(id: idCounter, kind: .added, oldLineNumber: nil, newLineNumber: j + 1, text: newLines[j]))
            j += 1
            idCounter += 1
        }
        return result
    }
}

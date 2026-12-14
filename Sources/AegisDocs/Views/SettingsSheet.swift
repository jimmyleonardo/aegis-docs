import AppKit
import SwiftUI

enum AegisSettingsSection: String, CaseIterable, Identifiable {
    case appearance = "Appearance"
    case sync = "Cloud & Sync"
    case updates = "Updates"
    case tools = "Tools & Hub"
    case backup = "Backup & Reset"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .appearance: return "paintbrush"
        case .sync: return "arrow.triangle.2.circlepath.icloud"
        case .updates: return "arrow.down.circle"
        case .tools: return "square.grid.2x2"
        case .backup: return "externaldrive"
        }
    }
}

/// Clean macOS Settings Popup Dialog (replaces the long overflow dropdown menu).
struct SettingsSheet: View {
    @Environment(DocStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var selectedSection: AegisSettingsSection = .appearance
    @State private var customColor: Color = AegisThemeManager.shared.accentColor
    @State private var isConfirmingReset: Bool = false

    let onOpenLivingLibrary: () -> Void
    let onOpenLiveSyncCenter: () -> Void
    let onOpenDiagramStudio: () -> Void
    let onOpenOnboarding: () -> Void
    let onSelectLibrarySpace: () -> Void

    private var accent: Color { AegisThemeManager.shared.accentColor }

    var body: some View {
        VStack(spacing: 0) {
            AegisPageHeader(
                title: "Settings",
                subtitle: "Appearance, Cloud Sync, Auto-Update, Tools & Workspace Management"
            ) {
                Button("Done") { dismiss() }
                    .buttonStyle(AegisPrimaryButtonStyle())
                    .keyboardShortcut(.cancelAction)
            }

            HSplitView {
                // Left Settings Category Rail
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(AegisSettingsSection.allCases) { section in
                        let isSelected = selectedSection == section
                        Button {
                            selectedSection = section
                        } label: {
                            HStack(spacing: 9) {
                                Image(systemName: section.icon)
                                    .font(.system(size: 13.5, weight: .medium))
                                    .foregroundStyle(isSelected ? .white : accent)
                                    .frame(width: 20)
                                Text(section.rawValue)
                                    .font(.system(size: 13, weight: isSelected ? .semibold : .medium))
                                    .foregroundStyle(isSelected ? .white : .primary)
                                Spacer()
                                if section == .updates && store.updater.hasUpdateAvailable {
                                    Circle()
                                        .fill(Color.green)
                                        .frame(width: 7, height: 7)
                                }
                            }
                            .padding(.horizontal, 10)
                            .frame(height: AegisDS.buttonHeight)
                            .background(
                                RoundedRectangle(cornerRadius: AegisDS.controlRadius)
                                    .fill(isSelected ? accent : Color.clear)
                            )
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }

                    Spacer()

                    Divider().opacity(0.45)

                    Button {
                        dismiss()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                            onOpenOnboarding()
                        }
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "hand.wave")
                                .font(.system(size: 13))
                                .foregroundStyle(.secondary)
                            Text("Welcome Tour")
                                .font(.system(size: 12.5, weight: .medium))
                                .foregroundStyle(.secondary)
                            Spacer()
                        }
                        .padding(.horizontal, 10)
                        .frame(height: 30)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                .padding(12)
                .frame(minWidth: 185, idealWidth: 195, maxWidth: 210)
                .background(Color(nsColor: .controlBackgroundColor).opacity(0.55))

                // Right Content Pane
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        switch selectedSection {
                        case .appearance:
                            appearanceSection
                        case .sync:
                            syncSection
                        case .updates:
                            updatesSection
                        case .tools:
                            toolsSection
                        case .backup:
                            backupSection
                        }
                    }
                    .padding(24)
                }
                .frame(minWidth: 480)
            }
        }
        .frame(width: 740, height: 540)
        .alert("Reset Workspace (Start Fresh)?", isPresented: $isConfirmingReset) {
            Button("Cancel", role: .cancel) {}
            Button("Clear Everything", role: .destructive) {
                store.resetWorkspaceToEmpty()
                dismiss()
            }
        } message: {
            Text("This will permanently remove all notes, snippets, courses, folders, links, blueprints, and canvas cards from your active storage (including iCloud/Google Drive). Local .md files on disk will NOT be deleted.")
        }
    }

    // MARK: - 1. Appearance

    private var appearanceSection: some View {
        let theme = AegisThemeManager.shared
        return VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Theme Mode")
                    .font(.headline)
                HStack(spacing: 8) {
                    ForEach(AppThemeMode.allCases) { mode in
                        AegisFilterPillButton(
                            title: mode.displayName,
                            isSelected: store.themeMode == mode
                        ) {
                            store.setThemeMode(mode)
                        }
                    }
                }
            }

            Divider().opacity(0.45)

            VStack(alignment: .leading, spacing: 10) {
                Text("Accent & Button Color")
                    .font(.headline)
                Text("Customize the primary accent color across buttons, active tabs, and highlights.")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                LazyVGrid(columns: [GridItem(.adaptive(minimum: 118), spacing: 8)], spacing: 8) {
                    ForEach(AccentColorPreset.presets) { preset in
                        let isSelected = theme.accentHex.caseInsensitiveCompare(preset.hex) == .orderedSame
                        Button {
                            theme.accentHex = preset.hex
                            customColor = preset.color
                        } label: {
                            HStack(spacing: 8) {
                                Circle()
                                    .fill(preset.color)
                                    .frame(width: 14, height: 14)
                                Text(preset.name)
                                    .font(.caption.weight(isSelected ? .semibold : .medium))
                                    .lineLimit(1)
                                Spacer()
                            }
                            .padding(.horizontal, 10)
                            .frame(height: AegisDS.buttonHeight)
                            .background(AegisDS.cardFill)
                            .clipShape(RoundedRectangle(cornerRadius: AegisDS.controlRadius))
                            .overlay(
                                RoundedRectangle(cornerRadius: AegisDS.controlRadius)
                                    .stroke(isSelected ? preset.color : AegisDS.cardBorder, lineWidth: isSelected ? 1.8 : 1)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }

                HStack(spacing: 12) {
                    ColorPicker("Custom Accent Color:", selection: $customColor, supportsOpacity: false)
                        .onChange(of: customColor) { _, newColor in
                            theme.setCustomColor(newColor)
                        }
                    Spacer()
                    Text(theme.accentHex.uppercased())
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                }
                .padding(.top, 4)
            }
        }
    }

    // MARK: - 2. Cloud & Sync

    private var syncSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Multi-Mac Cloud & Live Sync")
                    .font(.headline)
                Text("Active backend: \(store.activeSyncBackendName)")
                    .font(.caption.monospaced())
                    .foregroundStyle(accent)
            }

            settingsActionCard(
                icon: "arrow.triangle.2.circlepath.icloud",
                color: .blue,
                title: "Open Live Sync Center",
                subtitle: "Manage iCloud Drive, Google Drive, Online Docs Sync, Code Snippets Sync & Local Folders.",
                buttonTitle: "Open Sync Center",
                isPrimary: true
            ) {
                dismiss()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                    onOpenLiveSyncCenter()
                }
            }

            settingsActionCard(
                icon: store.isICloudSyncEnabled ? "checkmark.icloud.fill" : "icloud",
                color: store.isICloudSyncEnabled ? .green : .secondary,
                title: "iCloud Drive Quick Toggle",
                subtitle: store.isICloudSyncEnabled ? "Enabled — automatically syncing across your Macs with the same Apple ID." : "Disabled — turn on to sync via iCloud Drive.",
                buttonTitle: store.isICloudSyncEnabled ? "Turn Off" : "Enable iCloud"
            ) {
                store.customSyncFolderPath = nil
                store.toggleICloudSync()
            }

            settingsActionCard(
                icon: "folder.badge.gearshape",
                color: accent,
                title: "Google Drive / Custom Cloud Folder",
                subtitle: store.customSyncFolderPath ?? "Point to Google Drive, Dropbox, OneDrive, or a Git folder for cross-Apple-ID sync.",
                buttonTitle: "Choose Folder..."
            ) {
                store.chooseCustomCloudSyncFolder()
            }
        }
    }

    // MARK: - 3. Software Update

    private var updatesSection: some View {
        let updater = store.updater
        return VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 44, height: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text("AegisDocs v\(updater.currentVersion)")
                        .font(.headline)
                    Text("Automatic in-place macOS updater with SHA-256 & code-signature verification.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    dismiss()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                        Task { await updater.checkForUpdates(silent: false) }
                    }
                } label: {
                    Label(updater.hasUpdateAvailable ? "Install Update" : "Check Now", systemImage: "arrow.triangle.2.circlepath")
                }
                .buttonStyle(AegisPrimaryButtonStyle())
            }
            .padding(14)
            .background(AegisDS.cardFill)
            .clipShape(RoundedRectangle(cornerRadius: AegisDS.cardRadius))
            .overlay(RoundedRectangle(cornerRadius: AegisDS.cardRadius).stroke(AegisDS.cardBorder, lineWidth: 1))

            VStack(alignment: .leading, spacing: 8) {
                Text("Release Channel")
                    .font(.callout.weight(.semibold))
                HStack(spacing: 8) {
                    ForEach(UpdateChannel.allCases) { ch in
                        AegisFilterPillButton(title: ch.rawValue, isSelected: updater.channel == ch) {
                            updater.channel = ch
                        }
                    }
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("Background Check Frequency")
                    .font(.callout.weight(.semibold))
                HStack(spacing: 8) {
                    ForEach(UpdateCheckFrequency.allCases) { freq in
                        AegisFilterPillButton(title: freq.rawValue, isSelected: updater.frequency == freq) {
                            updater.frequency = freq
                        }
                    }
                }
            }
        }
    }

    // MARK: - 4. Tools & Living Library

    private var toolsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Power Tools & Living Library")
                .font(.headline)

            settingsActionCard(
                icon: "brain.head.profile",
                color: accent,
                title: "Living Library Hub",
                subtitle: "Health Radar, Unlinked Mentions, Cross-Doc Synthesis, Shared MCP Blackboard & Active Recall.",
                buttonTitle: "Open Hub",
                isPrimary: true
            ) {
                dismiss()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { onOpenLivingLibrary() }
            }

            settingsActionCard(
                icon: "point.3.connected.trianglepath.dotted",
                color: .teal,
                title: "Visual Diagram Studio (10 Types)",
                subtitle: "Generate interactive Architecture, Sequence, Workflow, ER & Agent diagrams.",
                buttonTitle: "Open Studio"
            ) {
                dismiss()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { onOpenDiagramStudio() }
            }

            settingsActionCard(
                icon: "cpu.fill",
                color: .orange,
                title: "Scan Repo → Architecture Map",
                subtitle: "Analyze a local codebase for cycles & hotspots, creating a Doc, Canvas & Blueprint.",
                buttonTitle: "Scan Repo..."
            ) {
                dismiss()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { store.scanLocalRepoArchitecture() }
            }

            HStack(spacing: 8) {
                Button {
                    dismiss()
                    onSelectLibrarySpace()
                    store.openOrCreateDailyNote()
                } label: {
                    Label("Daily Note", systemImage: "calendar")
                }
                .buttonStyle(AegisSecondaryButtonStyle())

                Button {
                    dismiss()
                    onSelectLibrarySpace()
                    store.openPlaygroundTab()
                } label: {
                    Label("Playground", systemImage: "play.rectangle")
                }
                .buttonStyle(AegisSecondaryButtonStyle())

                Button {
                    dismiss()
                    onSelectLibrarySpace()
                    store.openDashboardTab()
                } label: {
                    Label("Dashboard", systemImage: "square.grid.2x2")
                }
                .buttonStyle(AegisSecondaryButtonStyle())

                Button {
                    dismiss()
                    store.isShowingDocsetCatalog = true
                } label: {
                    Label("Docs Packs", systemImage: "arrow.down.circle")
                }
                .buttonStyle(AegisSecondaryButtonStyle())
            }
        }
    }

    // MARK: - 5. Backup & Reset

    private var backupSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Export, Import & Reset")
                .font(.headline)

            settingsActionCard(
                icon: "folder.badge.gearshape",
                color: .blue,
                title: "Export .md Vault Folder",
                subtitle: "Export all your Markdown notes into a standard Obsidian-compatible folder on disk.",
                buttonTitle: "Export Vault..."
            ) {
                store.exportVaultToMarkdownFolder()
            }

            settingsActionCard(
                icon: "square.and.arrow.up",
                color: accent,
                title: "JSON Full Backup",
                subtitle: "Export or import your full Library & Courses as a portable JSON file.",
                buttonTitle: "Export JSON..."
            ) {
                store.exportLibraryJSON()
            }

            HStack {
                Text("Restore from an existing JSON backup:")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Button {
                    store.importLibraryJSON()
                } label: {
                    Label("Import JSON Backup...", systemImage: "square.and.arrow.down")
                }
                .buttonStyle(AegisSecondaryButtonStyle())
            }
            .padding(.horizontal, 4)

            Divider().opacity(0.45)

            HStack(spacing: 14) {
                Image(systemName: "trash")
                    .font(.title3)
                    .foregroundStyle(.red)
                    .frame(width: 34, height: 34)
                    .background(Color.red.opacity(0.12))
                    .clipShape(RoundedRectangle(cornerRadius: 9))
                VStack(alignment: .leading, spacing: 2) {
                    Text("Reset Workspace (Start Fresh)")
                        .font(.callout.weight(.semibold))
                        .foregroundStyle(.red)
                    Text("Permanently clears all notes, folders, graph links, blueprints & canvas cards.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button(role: .destructive) {
                    isConfirmingReset = true
                } label: {
                    Text("Reset...")
                }
                .buttonStyle(AegisSecondaryButtonStyle())
            }
            .padding(14)
            .background(Color.red.opacity(0.06))
            .clipShape(RoundedRectangle(cornerRadius: AegisDS.cardRadius))
            .overlay(RoundedRectangle(cornerRadius: AegisDS.cardRadius).stroke(Color.red.opacity(0.22), lineWidth: 1))
        }
    }

    private func settingsActionCard(
        icon: String,
        color: Color,
        title: String,
        subtitle: String,
        buttonTitle: String,
        isPrimary: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(color)
                .frame(width: 34, height: 34)
                .background(color.opacity(0.14))
                .clipShape(RoundedRectangle(cornerRadius: 9))
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.callout.weight(.semibold))
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            Spacer()
            if isPrimary {
                Button(buttonTitle, action: action)
                    .buttonStyle(AegisPrimaryButtonStyle())
            } else {
                Button(buttonTitle, action: action)
                    .buttonStyle(AegisSecondaryButtonStyle())
            }
        }
        .padding(14)
        .background(AegisDS.cardFill)
        .clipShape(RoundedRectangle(cornerRadius: AegisDS.cardRadius))
        .overlay(RoundedRectangle(cornerRadius: AegisDS.cardRadius).stroke(AegisDS.cardBorder, lineWidth: 1))
    }
}

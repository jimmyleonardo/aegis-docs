import SwiftUI

struct AppUpdateSheet: View {
    @Environment(DocStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var selectedTab: UpdateSheetTab = .latest

    enum UpdateSheetTab: String, CaseIterable, Identifiable {
        case latest = "Update"
        case history = "Release History"
        case preferences = "Auto-Update Settings"

        var id: String { rawValue }
    }

    var body: some View {
        let updater = store.updater

        VStack(spacing: 0) {
            // Header
            HStack(spacing: 14) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 52, height: 52)

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 8) {
                        Text("Software Update")
                            .font(.title3.bold())
                        Text("v\(updater.currentVersion)")
                            .font(.caption.monospaced().weight(.semibold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(AegisDS.accent.opacity(0.14))
                            .foregroundStyle(AegisDS.accent)
                            .clipShape(Capsule())
                    }
                    if let last = updater.lastCheckedAt {
                        Text("Last checked \(last.formatted(.relative(presentation: .named))) • Channel: \(updater.channel.rawValue)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        Text("Automatic in-place macOS updater • Channel: \(updater.channel.rawValue)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Button("Close") { dismiss() }
                    .buttonStyle(AegisSecondaryButtonStyle())
                    .keyboardShortcut(.cancelAction)
            }
            .padding(20)
            .background(.bar)

            Divider().opacity(0.55)

            // Unified Tab Strip
            HStack(spacing: 6) {
                ForEach(UpdateSheetTab.allCases) { tab in
                    AegisFilterPillButton(
                        title: tab.rawValue,
                        isSelected: selectedTab == tab
                    ) {
                        selectedTab = tab
                    }
                }
                Spacer()
                Button {
                    Task { await updater.checkForUpdates(silent: false) }
                } label: {
                    Label("Check Now", systemImage: "arrow.clockwise")
                }
                .buttonStyle(AegisSecondaryButtonStyle())
                .disabled(updater.isBusy)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)

            Divider().opacity(0.4)

            // Body
            Group {
                switch selectedTab {
                case .latest:
                    latestUpdateBody(updater: updater)
                case .history:
                    releaseHistoryBody(updater: updater)
                case .preferences:
                    preferencesBody(updater: updater)
                }
            }
            .padding(22)
        }
        .frame(width: 600)
        .frame(minHeight: 420)
    }

    @ViewBuilder
    private func latestUpdateBody(updater: AppUpdaterService) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            switch updater.status {
            case .idle, .checking:
                VStack(spacing: 12) {
                    ProgressView()
                        .controlSize(.regular)
                    Text("Checking GitHub Releases (\(updater.channel.rawValue) channel)...")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, minHeight: 220)

            case .upToDate(let current):
                VStack(spacing: 12) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 44))
                        .foregroundStyle(.green)
                    Text("AegisDocs is up to date")
                        .font(.headline)
                    Text("You are running v\(current), the latest release on the \(updater.channel.rawValue) channel.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity, minHeight: 220)

            case .updateAvailable(let version):
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 10) {
                        Image(systemName: "sparkles")
                            .font(.title3)
                            .foregroundStyle(AegisDS.accent)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("AegisDocs v\(version) is available")
                                .font(.headline)
                            HStack(spacing: 10) {
                                if let date = updater.latestRelease?.formattedDate, !date.isEmpty {
                                    Text("Released \(date)")
                                }
                                if let size = updater.latestRelease?.formattedSize {
                                    Text("• \(size)")
                                }
                                if updater.latestRelease?.prerelease == true {
                                    Text("• Pre-release")
                                        .foregroundStyle(.orange)
                                }
                            }
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        }
                        Spacer()
                    }

                    if let notes = updater.latestRelease?.body, !notes.isEmpty {
                        ScrollView {
                            Text(LocalizedStringKey(notes))
                                .font(.callout)
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(14)
                        }
                        .frame(maxHeight: 210)
                        .background(AegisDS.cardFill)
                        .clipShape(RoundedRectangle(cornerRadius: AegisDS.cardRadius))
                        .overlay(RoundedRectangle(cornerRadius: AegisDS.cardRadius).stroke(AegisDS.cardBorder, lineWidth: 1))
                    }

                    HStack(spacing: 8) {
                        Button {
                            Task { await updater.downloadAndInstallInPlace() }
                        } label: {
                            Label(
                                updater.canSelfUpdateInPlace ? "Install & Relaunch" : "Download & Open DMG",
                                systemImage: "arrow.down.circle.fill"
                            )
                        }
                        .buttonStyle(AegisPrimaryButtonStyle())

                        if updater.canSelfUpdateInPlace {
                            Button {
                                Task { await updater.downloadAndOpenLatestDMG() }
                            } label: {
                                Label("Open DMG", systemImage: "externaldrive")
                            }
                            .buttonStyle(AegisSecondaryButtonStyle())
                        }

                        if let html = updater.latestRelease?.htmlURL, let url = URL(string: html) {
                            Button {
                                NSWorkspace.shared.open(url)
                            } label: {
                                Label("GitHub", systemImage: "safari")
                            }
                            .buttonStyle(AegisSecondaryButtonStyle())
                        }

                        Spacer()

                        Button("Skip Version") {
                            updater.skipCurrentAvailableVersion()
                        }
                        .buttonStyle(AegisSecondaryButtonStyle())
                    }
                }

            case .downloading(let fraction, let text):
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Label("Downloading Update...", systemImage: "arrow.down.circle")
                            .font(.headline)
                        Spacer()
                        Text("\(Int(fraction * 100))%")
                            .font(.callout.monospaced().weight(.semibold))
                            .foregroundStyle(AegisDS.accent)
                    }
                    ProgressView(value: fraction)
                        .progressViewStyle(.linear)
                        .tint(AegisDS.accent)
                    HStack {
                        Text(text)
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("Cancel") {
                            updater.cancelDownload()
                        }
                        .buttonStyle(AegisSecondaryButtonStyle())
                    }
                }
                .padding(18)
                .background(AegisDS.cardFill)
                .clipShape(RoundedRectangle(cornerRadius: AegisDS.cardRadius))
                .overlay(RoundedRectangle(cornerRadius: AegisDS.cardRadius).stroke(AegisDS.cardBorder, lineWidth: 1))

            case .verifying(let msg), .installing(let msg):
                VStack(spacing: 12) {
                    ProgressView()
                    Text(msg)
                        .font(.callout.weight(.medium))
                    if let sha = updater.verifiedSHA256 {
                        Text("SHA-256: \(sha.prefix(24))...")
                            .font(.caption2.monospaced())
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 200)

            case .readyToRelaunch(let version):
                VStack(spacing: 12) {
                    Image(systemName: "arrow.triangle.2.circlepath.circle.fill")
                        .font(.system(size: 42))
                        .foregroundStyle(AegisDS.accent)
                    Text("Relaunching AegisDocs v\(version)...")
                        .font(.headline)
                    Text("Installing verified bundle atomically and restarting.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, minHeight: 200)

            case .error(let message):
                VStack(alignment: .leading, spacing: 12) {
                    Label("Update Check Error", systemImage: "exclamationmark.triangle")
                        .font(.headline)
                        .foregroundStyle(.orange)
                    Text(message)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    Button {
                        Task { await updater.checkForUpdates(silent: false) }
                    } label: {
                        Label("Try Again", systemImage: "arrow.clockwise")
                    }
                    .buttonStyle(AegisPrimaryButtonStyle())
                }
                .padding(18)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(AegisDS.cardFill)
                .clipShape(RoundedRectangle(cornerRadius: AegisDS.cardRadius))
                .overlay(RoundedRectangle(cornerRadius: AegisDS.cardRadius).stroke(AegisDS.cardBorder, lineWidth: 1))
            }
        }
    }

    @ViewBuilder
    private func releaseHistoryBody(updater: AppUpdaterService) -> some View {
        if updater.recentReleases.isEmpty {
            VStack(spacing: 10) {
                Image(systemName: "clock.arrow.circlepath")
                    .font(.system(size: 36))
                    .foregroundStyle(.secondary)
                Text("No release history loaded yet.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Button("Fetch Releases") {
                    Task { await updater.checkForUpdates(silent: false) }
                }
                .buttonStyle(AegisPrimaryButtonStyle())
            }
            .frame(maxWidth: .infinity, minHeight: 220)
        } else {
            ScrollView {
                VStack(spacing: 12) {
                    ForEach(updater.recentReleases) { release in
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 8) {
                                Text(release.name?.isEmpty == false ? release.name! : release.tagName)
                                    .font(.callout.weight(.semibold))
                                Text("v\(release.cleanVersion)")
                                    .font(.caption.monospaced())
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(AegisDS.subtleFill)
                                    .clipShape(Capsule())
                                if release.cleanVersion == updater.currentVersion {
                                    Text("Installed")
                                        .font(.caption2.weight(.semibold))
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 2)
                                        .background(Color.green.opacity(0.16))
                                        .foregroundStyle(.green)
                                        .clipShape(Capsule())
                                }
                                if release.prerelease == true {
                                    Text("Beta")
                                        .font(.caption2.weight(.semibold))
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 2)
                                        .background(Color.orange.opacity(0.16))
                                        .foregroundStyle(.orange)
                                        .clipShape(Capsule())
                                }
                                Spacer()
                                Text(release.formattedDate)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }

                            if let body = release.body, !body.isEmpty {
                                Text(body)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(5)
                            }
                        }
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(AegisDS.cardFill)
                        .clipShape(RoundedRectangle(cornerRadius: AegisDS.cardRadius))
                        .overlay(RoundedRectangle(cornerRadius: AegisDS.cardRadius).stroke(AegisDS.cardBorder, lineWidth: 1))
                    }
                }
            }
            .frame(maxHeight: 280)
        }
    }

    @ViewBuilder
    private func preferencesBody(updater: AppUpdaterService) -> some View {
        @Bindable var updater = updater
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Release Channel")
                    .font(.callout.weight(.semibold))
                Text("Choose Stable for tested builds or Beta to preview upcoming features early.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                HStack(spacing: 8) {
                    ForEach(UpdateChannel.allCases) { ch in
                        AegisFilterPillButton(title: ch.rawValue, isSelected: updater.channel == ch) {
                            updater.channel = ch
                            Task { await updater.checkForUpdates(silent: true) }
                        }
                    }
                }
            }

            Divider().opacity(0.4)

            VStack(alignment: .leading, spacing: 8) {
                Text("Automatic Background Checks")
                    .font(.callout.weight(.semibold))
                Text("AegisDocs checks GitHub Releases silently in the background and shows a non-intrusive banner when ready.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                HStack(spacing: 8) {
                    ForEach(UpdateCheckFrequency.allCases) { freq in
                        AegisFilterPillButton(title: freq.rawValue, isSelected: updater.frequency == freq) {
                            updater.frequency = freq
                        }
                    }
                }
            }

            if let skipped = updater.skippedVersion {
                Divider().opacity(0.4)
                HStack {
                    Text("Skipped version: v\(skipped)")
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Clear Skipped") {
                        updater.skippedVersion = nil
                    }
                    .buttonStyle(AegisSecondaryButtonStyle())
                }
            }

            Spacer()
        }
        .frame(maxWidth: .infinity, minHeight: 220, alignment: .topLeading)
    }
}

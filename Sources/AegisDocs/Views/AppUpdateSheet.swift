import SwiftUI

struct AppUpdateSheet: View {
    @Environment(DocStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let updater = store.updater

        VStack(spacing: 0) {
            HStack(spacing: 14) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 52, height: 52)

                VStack(alignment: .leading, spacing: 3) {
                    Text("Software Update")
                        .font(.title3.bold())
                    Text("Current version: v\(updater.currentVersion)")
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Close") { dismiss() }
                    .buttonStyle(AegisSecondaryButtonStyle())
                    .keyboardShortcut(.cancelAction)
            }
            .padding(20)
            .background(.bar)

            Divider().opacity(0.55)

            VStack(alignment: .leading, spacing: 16) {
                switch updater.status {
                case .idle, .checking:
                    HStack(spacing: 12) {
                        ProgressView()
                        Text("Checking GitHub Releases for updates...")
                            .font(.callout)
                    }
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 32)

                case .upToDate(let current):
                    VStack(spacing: 10) {
                        Image(systemName: "checkmark.seal.fill")
                            .font(.system(size: 40))
                            .foregroundStyle(.green)
                        Text("You're up to date!")
                            .font(.headline)
                        Text("AegisDocs v\(current) is the latest version available.")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 26)

                case .updateAvailable(let version):
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 8) {
                            Image(systemName: "sparkles")
                                .foregroundStyle(AegisDS.accent)
                            Text("New Version Available: v\(version)")
                                .font(.headline)
                        }

                        if let notes = updater.latestRelease?.body, !notes.isEmpty {
                            ScrollView {
                                Text(notes)
                                    .font(.callout)
                                    .textSelection(.enabled)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(14)
                            }
                            .frame(maxHeight: 200)
                            .background(AegisDS.cardFill)
                            .clipShape(RoundedRectangle(cornerRadius: AegisDS.cardRadius))
                            .overlay(RoundedRectangle(cornerRadius: AegisDS.cardRadius).stroke(AegisDS.cardBorder, lineWidth: 1))
                        }

                        HStack(spacing: 10) {
                            Button {
                                Task { await updater.downloadAndOpenLatestDMG() }
                            } label: {
                                Label("Download & Open DMG", systemImage: "arrow.down.circle.fill")
                            }
                            .buttonStyle(AegisPrimaryButtonStyle())

                            if let html = updater.latestRelease?.htmlURL, let url = URL(string: html) {
                                Button {
                                    NSWorkspace.shared.open(url)
                                } label: {
                                    Label("View on GitHub", systemImage: "safari")
                                }
                                .buttonStyle(AegisSecondaryButtonStyle())
                            }
                        }
                    }

                case .downloading(let progress):
                    HStack(spacing: 12) {
                        ProgressView()
                        Text(progress)
                            .font(.callout)
                    }
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 32)

                case .error(let message):
                    VStack(alignment: .leading, spacing: 10) {
                        Label("Unable to Check for Updates", systemImage: "exclamationmark.triangle")
                            .font(.headline)
                            .foregroundStyle(.orange)
                        Text(message)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Button("Try Again") {
                            Task { await updater.checkForUpdates(silent: false) }
                        }
                        .buttonStyle(AegisSecondaryButtonStyle())
                    }
                }
            }
            .padding(22)
        }
        .frame(width: 500)
    }
}

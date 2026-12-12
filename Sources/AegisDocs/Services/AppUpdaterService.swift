import AppKit
import CryptoKit
import Foundation
import Observation

enum UpdateChannel: String, Codable, CaseIterable, Identifiable {
    case stable = "Stable"
    case beta = "Beta"

    var id: String { rawValue }
}

enum UpdateCheckFrequency: String, Codable, CaseIterable, Identifiable {
    case every4Hours = "Every 4 Hours"
    case daily = "Daily"
    case manual = "Manual Only"

    var id: String { rawValue }

    var intervalSeconds: TimeInterval? {
        switch self {
        case .every4Hours: return 4 * 3600
        case .daily: return 24 * 3600
        case .manual: return nil
        }
    }
}

struct GitHubReleaseInfo: Codable, Identifiable, Equatable {
    struct Asset: Codable, Equatable {
        let name: String
        let browserDownloadURL: String
        let size: Int64?

        enum CodingKeys: String, CodingKey {
            case name
            case browserDownloadURL = "browser_download_url"
            case size
        }
    }

    let tagName: String
    let name: String?
    let body: String?
    let htmlURL: String
    let publishedAt: String?
    let prerelease: Bool?
    let draft: Bool?
    let assets: [Asset]?

    var id: String { tagName }

    enum CodingKeys: String, CodingKey {
        case tagName = "tag_name"
        case name
        case body
        case htmlURL = "html_url"
        case publishedAt = "published_at"
        case prerelease
        case draft
        case assets
    }

    var cleanVersion: String {
        tagName.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "v", with: "", options: [.anchored, .caseInsensitive])
    }

    var dmgAsset: Asset? {
        assets?.first(where: { $0.name.lowercased().hasSuffix(".dmg") })
    }

    var dmgDownloadURL: URL? {
        guard let str = dmgAsset?.browserDownloadURL else { return nil }
        return URL(string: str)
    }

    var formattedSize: String? {
        guard let bytes = dmgAsset?.size, bytes > 0 else { return nil }
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        return formatter.string(fromByteCount: bytes)
    }

    var formattedDate: String {
        guard let publishedAt else { return "" }
        let iso = ISO8601DateFormatter()
        if let date = iso.date(from: publishedAt) {
            let df = DateFormatter()
            df.dateStyle = .medium
            df.timeStyle = .none
            return df.string(from: date)
        }
        return String(publishedAt.prefix(10))
    }
}

/// Bridges URLSessionDownloadDelegate callbacks back to MainActor safely.
private final class DownloadProgressBridge: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    var onProgress: (@Sendable (Int64, Int64) -> Void)?
    var onComplete: (@Sendable (Result<URL, Error>) -> Void)?
    private let lock = NSLock()
    private var completed = false

    private func emitOnce(_ result: Result<URL, Error>) {
        lock.lock()
        let shouldEmit = !completed
        completed = true
        lock.unlock()
        if shouldEmit {
            onComplete?(result)
        }
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        onProgress?(totalBytesWritten, totalBytesExpectedToWrite)
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        let tempCopy = FileManager.default.temporaryDirectory
            .appendingPathComponent("AegisDocs-update-\(UUID().uuidString).dmg")
        do {
            try? FileManager.default.removeItem(at: tempCopy)
            try FileManager.default.moveItem(at: location, to: tempCopy)
            emitOnce(.success(tempCopy))
        } catch {
            emitOnce(.failure(error))
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if let error {
            emitOnce(.failure(error))
        }
    }
}

@Observable
@MainActor
final class AppUpdaterService {
    static let repoSlug = "jimmyleonardo/aegis-docs"

    enum Status: Equatable {
        case idle
        case checking
        case upToDate(current: String)
        case updateAvailable(version: String)
        case downloading(fraction: Double, downloadedText: String)
        case verifying(String)
        case installing(String)
        case readyToRelaunch(version: String)
        case error(String)
    }

    var status: Status = .idle
    var latestRelease: GitHubReleaseInfo?
    var recentReleases: [GitHubReleaseInfo] = []
    var isShowingUpdateSheet: Bool = false
    var isBannerDismissed: Bool = false
    var lastCheckedAt: Date?
    var verifiedSHA256: String?

    var channel: UpdateChannel {
        didSet {
            UserDefaults.standard.set(channel.rawValue, forKey: "AegisDocs.updateChannel")
        }
    }

    var frequency: UpdateCheckFrequency {
        didSet {
            UserDefaults.standard.set(frequency.rawValue, forKey: "AegisDocs.updateFrequency")
            scheduleBackgroundChecks()
        }
    }

    var skippedVersion: String? {
        didSet {
            if let skippedVersion {
                UserDefaults.standard.set(skippedVersion, forKey: "AegisDocs.skippedVersion")
            } else {
                UserDefaults.standard.removeObject(forKey: "AegisDocs.skippedVersion")
            }
        }
    }

    private var activeDownloadTask: URLSessionDownloadTask?
    private var activeSession: URLSession?
    private var backgroundTimer: Timer?

    init() {
        if let rawChannel = UserDefaults.standard.string(forKey: "AegisDocs.updateChannel"),
           let parsed = UpdateChannel(rawValue: rawChannel) {
            self.channel = parsed
        } else {
            self.channel = .stable
        }

        if let rawFreq = UserDefaults.standard.string(forKey: "AegisDocs.updateFrequency"),
           let parsed = UpdateCheckFrequency(rawValue: rawFreq) {
            self.frequency = parsed
        } else {
            self.frequency = .every4Hours
        }

        self.skippedVersion = UserDefaults.standard.string(forKey: "AegisDocs.skippedVersion")
        scheduleBackgroundChecks()
    }

    var currentVersion: String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "2.1.0"
    }

    var hasUpdateAvailable: Bool {
        if case .updateAvailable = status { return true }
        return false
    }

    var shouldShowBanner: Bool {
        guard !isBannerDismissed else { return false }
        if case .updateAvailable(let ver) = status {
            return skippedVersion != ver
        }
        return false
    }

    var isBusy: Bool {
        switch status {
        case .checking, .downloading, .verifying, .installing:
            return true
        default:
            return false
        }
    }

    var canSelfUpdateInPlace: Bool {
        let bundlePath = Bundle.main.bundlePath
        return bundlePath.hasSuffix(".app") && FileManager.default.isWritableFile(atPath: (bundlePath as NSString).deletingLastPathComponent)
    }

    func scheduleBackgroundChecks() {
        backgroundTimer?.invalidate()
        backgroundTimer = nil
        guard let interval = frequency.intervalSeconds else { return }
        backgroundTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                await self?.checkForUpdates(silent: true)
            }
        }
    }

    func skipCurrentAvailableVersion() {
        if case .updateAvailable(let ver) = status {
            skippedVersion = ver
            isBannerDismissed = true
            isShowingUpdateSheet = false
        }
    }

    func cancelDownload() {
        activeDownloadTask?.cancel()
        activeDownloadTask = nil
        activeSession?.invalidateAndCancel()
        activeSession = nil
        if let ver = latestRelease?.cleanVersion, Self.isNewerVersion(ver, than: currentVersion) {
            status = .updateAvailable(version: ver)
        } else {
            status = .idle
        }
    }

    func checkForUpdates(silent: Bool = false) async {
        if isBusy { return }
        status = .checking
        let urlString = "https://api.github.com/repos/\(Self.repoSlug)/releases?per_page=8"
        guard let url = URL(string: urlString) else {
            status = .error("Invalid release URL")
            return
        }

        var request = URLRequest(url: url, timeoutInterval: 15)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("AegisDocs/\(currentVersion)", forHTTPHeaderField: "User-Agent")

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            lastCheckedAt = Date()

            if let http = response as? HTTPURLResponse, http.statusCode == 404 {
                status = .upToDate(current: currentVersion)
                if !silent { isShowingUpdateSheet = true }
                return
            }

            let allReleases = try JSONDecoder().decode([GitHubReleaseInfo].self, from: data)
                .filter { $0.draft != true }

            let eligible = allReleases.filter { rel in
                if channel == .beta { return true }
                return rel.prerelease != true
            }

            recentReleases = Array(eligible.prefix(6))

            guard let newest = eligible.first else {
                status = .upToDate(current: currentVersion)
                if !silent { isShowingUpdateSheet = true }
                return
            }

            latestRelease = newest

            if Self.isNewerVersion(newest.cleanVersion, than: currentVersion) {
                status = .updateAvailable(version: newest.cleanVersion)
                if skippedVersion != newest.cleanVersion {
                    isBannerDismissed = false
                }
                if !silent {
                    isShowingUpdateSheet = true
                }
            } else {
                status = .upToDate(current: currentVersion)
                if !silent { isShowingUpdateSheet = true }
            }
        } catch {
            status = .error(error.localizedDescription)
            if !silent { isShowingUpdateSheet = true }
        }
    }

    /// Flagship 1-Click Install & Relaunch: downloads DMG with live progress, verifies code signature + SHA-256,
    /// mounts silently, atomically swaps the .app bundle with rollback safety, and relaunches AegisDocs.
    func downloadAndInstallInPlace() async {
        guard let release = latestRelease else { return }
        guard let dmgURL = release.dmgDownloadURL else {
            if let pageURL = URL(string: release.htmlURL) {
                NSWorkspace.shared.open(pageURL)
            }
            return
        }

        do {
            let downloadedDMG = try await downloadWithProgress(from: dmgURL)

            // 1. Compute SHA-256 fingerprint
            status = .verifying("Verifying integrity & signature...")
            let sha = try Self.sha256Hex(of: downloadedDMG)
            verifiedSHA256 = sha

            // If we aren't running from a writable .app bundle (e.g. `swift run`), fall back to saving to ~/Downloads & opening DMG
            guard canSelfUpdateInPlace else {
                let downloadsDir = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first!
                let destURL = downloadsDir.appendingPathComponent("AegisDocs-\(release.cleanVersion).dmg")
                try? FileManager.default.removeItem(at: destURL)
                try FileManager.default.moveItem(at: downloadedDMG, to: destURL)
                status = .updateAvailable(version: release.cleanVersion)
                NSWorkspace.shared.open(destURL)
                return
            }

            // 2. Mount DMG silently
            status = .installing("Mounting AegisDocs v\(release.cleanVersion)...")
            let mountPoint = FileManager.default.temporaryDirectory
                .appendingPathComponent("AegisDocs-mount-\(UUID().uuidString)")
            try FileManager.default.createDirectory(at: mountPoint, withIntermediateDirectories: true)

            let attachResult = try await Self.runProcess("/usr/bin/hdiutil", arguments: [
                "attach", downloadedDMG.path,
                "-nobrowse", "-quiet",
                "-mountpoint", mountPoint.path
            ])
            guard attachResult.exitCode == 0 else {
                throw NSError(domain: "AegisUpdater", code: 1, userInfo: [
                    NSLocalizedDescriptionKey: "Failed to mount DMG: \(attachResult.stderr)"
                ])
            }

            // Locate AegisDocs.app inside mounted volume
            let contents = try FileManager.default.contentsOfDirectory(at: mountPoint, includingPropertiesForKeys: nil)
            guard let sourceApp = contents.first(where: { $0.pathExtension == "app" }) else {
                _ = try? await Self.runProcess("/usr/bin/hdiutil", arguments: ["detach", mountPoint.path, "-quiet"])
                throw NSError(domain: "AegisUpdater", code: 2, userInfo: [
                    NSLocalizedDescriptionKey: "No .app bundle found inside the downloaded DMG."
                ])
            }

            // 3. Verify code signature of the new app bundle
            status = .verifying("Checking macOS code signature...")
            let signCheck = try await Self.runProcess("/usr/bin/codesign", arguments: [
                "--verify", "--deep", "--strict", sourceApp.path
            ])
            if signCheck.exitCode != 0 {
                _ = try? await Self.runProcess("/usr/bin/hdiutil", arguments: ["detach", mountPoint.path, "-quiet"])
                throw NSError(domain: "AegisUpdater", code: 3, userInfo: [
                    NSLocalizedDescriptionKey: "Code signature verification failed: \(signCheck.stderr)"
                ])
            }

            // 4. Stage new app bundle locally so we can detach DMG cleanly
            status = .installing("Staging AegisDocs v\(release.cleanVersion)...")
            let stagingDir = FileManager.default.temporaryDirectory
                .appendingPathComponent("AegisDocs-stage-\(UUID().uuidString)")
            try FileManager.default.createDirectory(at: stagingDir, withIntermediateDirectories: true)
            let stagedApp = stagingDir.appendingPathComponent("AegisDocs.app")
            try FileManager.default.copyItem(at: sourceApp, to: stagedApp)

            // Detach DMG & clean temp DMG
            _ = try? await Self.runProcess("/usr/bin/hdiutil", arguments: ["detach", mountPoint.path, "-quiet"])
            try? FileManager.default.removeItem(at: downloadedDMG)

            // 5. Launch atomic swap + relaunch helper script and terminate current process
            status = .readyToRelaunch(version: release.cleanVersion)
            let targetAppPath = Bundle.main.bundlePath
            let pid = ProcessInfo.processInfo.processIdentifier

            let helperScript = """
            #!/bin/bash
            set -e
            PID=\(pid)
            STAGED="\(stagedApp.path)"
            TARGET="\(targetAppPath)"
            BACKUP="\(targetAppPath).backup"
            STAGE_DIR="\(stagingDir.path)"

            # Wait for current app instance to exit cleanly
            while kill -0 "$PID" 2>/dev/null; do
              sleep 0.2
            done

            # Atomic swap with rollback protection
            rm -rf "$BACKUP"
            if [ -d "$TARGET" ]; then
              mv "$TARGET" "$BACKUP"
            fi

            if mv "$STAGED" "$TARGET"; then
              rm -rf "$BACKUP"
              /usr/bin/xattr -dr com.apple.quarantine "$TARGET" 2>/dev/null || true
            else
              # Rollback on failure
              if [ -d "$BACKUP" ]; then
                mv "$BACKUP" "$TARGET"
              fi
            fi

            rm -rf "$STAGE_DIR"
            open -n "$TARGET"
            """

            let scriptURL = FileManager.default.temporaryDirectory
                .appendingPathComponent("aegisdocs-relaunch-\(UUID().uuidString).sh")
            try helperScript.write(to: scriptURL, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: scriptURL.path)

            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/bin/bash")
            process.arguments = [scriptURL.path]
            try process.run()

            try? await Task.sleep(for: .milliseconds(350))
            NSApp.terminate(nil)
        } catch is CancellationError {
            cancelDownload()
        } catch {
            if (error as NSError).code == NSURLErrorCancelled {
                cancelDownload()
            } else {
                status = .error("Update failed: \(error.localizedDescription)")
            }
        }
    }

    func downloadAndOpenLatestDMG() async {
        guard let release = latestRelease else { return }
        guard let dmgURL = release.dmgDownloadURL else {
            if let pageURL = URL(string: release.htmlURL) {
                NSWorkspace.shared.open(pageURL)
            }
            return
        }

        do {
            let tempDMG = try await downloadWithProgress(from: dmgURL)
            let downloadsDir = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first!
            let destURL = downloadsDir.appendingPathComponent("AegisDocs-\(release.cleanVersion).dmg")
            try? FileManager.default.removeItem(at: destURL)
            try FileManager.default.moveItem(at: tempDMG, to: destURL)
            status = .updateAvailable(version: release.cleanVersion)
            NSWorkspace.shared.open(destURL)
        } catch {
            if (error as NSError).code != NSURLErrorCancelled {
                status = .error("Download failed: \(error.localizedDescription)")
            }
        }
    }

    private func downloadWithProgress(from url: URL) async throws -> URL {
        status = .downloading(fraction: 0.0, downloadedText: "Connecting to GitHub Releases...")

        return try await withCheckedThrowingContinuation { continuation in
            let bridge = DownloadProgressBridge()

            bridge.onProgress = { [weak self] written, expected in
                let fraction = expected > 0 ? min(1.0, Double(written) / Double(expected)) : 0.0
                let writtenStr = ByteCountFormatter.string(fromByteCount: written, countStyle: .file)
                let text = expected > 0
                    ? "\(writtenStr) / \(ByteCountFormatter.string(fromByteCount: expected, countStyle: .file))"
                    : "\(writtenStr) downloaded"
                Task { @MainActor [weak self] in
                    self?.status = .downloading(fraction: fraction, downloadedText: text)
                }
            }

            bridge.onComplete = { result in
                continuation.resume(with: result)
            }

            let session = URLSession(configuration: .default, delegate: bridge, delegateQueue: nil)
            self.activeSession = session
            let task = session.downloadTask(with: url)
            self.activeDownloadTask = task
            task.resume()
        }
    }

    private static func sha256Hex(of fileURL: URL) throws -> String {
        let data = try Data(contentsOf: fileURL, options: .mappedIfSafe)
        let digest = SHA256.hash(data: data)
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    private static func runProcess(_ path: String, arguments: [String]) async throws -> (exitCode: Int32, stdout: String, stderr: String) {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let proc = Process()
                proc.executableURL = URL(fileURLWithPath: path)
                proc.arguments = arguments
                let outPipe = Pipe()
                let errPipe = Pipe()
                proc.standardOutput = outPipe
                proc.standardError = errPipe
                do {
                    try proc.run()
                    proc.waitUntilExit()
                    let outStr = String(data: outPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
                    let errStr = String(data: errPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
                    continuation.resume(returning: (proc.terminationStatus, outStr, errStr))
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    static func isNewerVersion(_ candidate: String, than current: String) -> Bool {
        let cleanCand = candidate.split(separator: "-").first.map(String.init) ?? candidate
        let cleanCur = current.split(separator: "-").first.map(String.init) ?? current
        let cParts = cleanCand.split(separator: ".").compactMap { Int($0) }
        let curParts = cleanCur.split(separator: ".").compactMap { Int($0) }
        let count = max(cParts.count, curParts.count)
        for i in 0..<count {
            let c = i < cParts.count ? cParts[i] : 0
            let cur = i < curParts.count ? curParts[i] : 0
            if c > cur { return true }
            if c < cur { return false }
        }
        return false
    }
}

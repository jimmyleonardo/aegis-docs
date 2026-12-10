import AppKit
import Foundation
import Observation

struct GitHubReleaseInfo: Codable {
    struct Asset: Codable {
        let name: String
        let browserDownloadURL: String

        enum CodingKeys: String, CodingKey {
            case name
            case browserDownloadURL = "browser_download_url"
        }
    }

    let tagName: String
    let name: String?
    let body: String?
    let htmlURL: String
    let publishedAt: String?
    let assets: [Asset]?

    enum CodingKeys: String, CodingKey {
        case tagName = "tag_name"
        case name
        case body
        case htmlURL = "html_url"
        case publishedAt = "published_at"
        case assets
    }

    var cleanVersion: String {
        tagName.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "v", with: "", options: [.anchored, .caseInsensitive])
    }

    var dmgDownloadURL: URL? {
        if let dmg = assets?.first(where: { $0.name.lowercased().hasSuffix(".dmg") }),
           let url = URL(string: dmg.browserDownloadURL) {
            return url
        }
        return nil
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
        case downloading(progress: String)
        case error(String)
    }

    var status: Status = .idle
    var latestRelease: GitHubReleaseInfo?
    var isShowingUpdateSheet: Bool = false
    var lastCheckedAt: Date?

    var currentVersion: String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "2.0.0"
    }

    var hasUpdateAvailable: Bool {
        if case .updateAvailable = status { return true }
        return false
    }

    func checkForUpdates(silent: Bool = false) async {
        status = .checking
        let urlString = "https://api.github.com/repos/\(Self.repoSlug)/releases/latest"
        guard let url = URL(string: urlString) else {
            status = .error("Invalid release URL")
            return
        }

        var request = URLRequest(url: url, timeoutInterval: 12)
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

            let release = try JSONDecoder().decode(GitHubReleaseInfo.self, from: data)
            latestRelease = release

            if Self.isNewerVersion(release.cleanVersion, than: currentVersion) {
                status = .updateAvailable(version: release.cleanVersion)
                isShowingUpdateSheet = true
            } else {
                status = .upToDate(current: currentVersion)
                if !silent { isShowingUpdateSheet = true }
            }
        } catch {
            status = .error(error.localizedDescription)
            if !silent { isShowingUpdateSheet = true }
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

        status = .downloading(progress: "Downloading AegisDocs v\(release.cleanVersion)...")
        do {
            let (tempURL, _) = try await URLSession.shared.download(from: dmgURL)
            let downloadsDir = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first!
            let destURL = downloadsDir.appendingPathComponent("AegisDocs-\(release.cleanVersion).dmg")
            try? FileManager.default.removeItem(at: destURL)
            try FileManager.default.moveItem(at: tempURL, to: destURL)
            status = .updateAvailable(version: release.cleanVersion)
            NSWorkspace.shared.open(destURL)
        } catch {
            status = .error("Download failed: \(error.localizedDescription)")
        }
    }

    static func isNewerVersion(_ candidate: String, than current: String) -> Bool {
        let cParts = candidate.split(separator: ".").compactMap { Int($0) }
        let curParts = current.split(separator: ".").compactMap { Int($0) }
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

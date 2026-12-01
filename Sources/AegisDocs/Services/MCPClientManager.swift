import Foundation
import Observation

struct MCPClientTarget: Identifiable, Hashable {
    let id: String
    let name: String
    let subtitle: String
    let icon: String
    let configPath: String

    var configURL: URL {
        URL(fileURLWithPath: (configPath as NSString).expandingTildeInPath)
    }

    var isConfigDirInstalled: Bool {
        let fm = FileManager.default
        return fm.fileExists(atPath: configURL.path) ||
            fm.fileExists(atPath: configURL.deletingLastPathComponent().path)
    }
}

@Observable
@MainActor
final class MCPClientManager {
    static let serverKey = "aegisdocs"

    let clients: [MCPClientTarget] = [
        MCPClientTarget(
            id: "antigravity",
            name: "Antigravity",
            subtitle: "~/.gemini/antigravity/mcp_config.json",
            icon: "sparkles",
            configPath: "~/.gemini/antigravity/mcp_config.json"
        ),
        MCPClientTarget(
            id: "claude-code",
            name: "Claude Code CLI",
            subtitle: "~/.claude.json",
            icon: "terminal.fill",
            configPath: "~/.claude.json"
        ),
        MCPClientTarget(
            id: "claude-desktop",
            name: "Claude Desktop",
            subtitle: "~/Library/Application Support/Claude/claude_desktop_config.json",
            icon: "desktopcomputer",
            configPath: "~/Library/Application Support/Claude/claude_desktop_config.json"
        ),
        MCPClientTarget(
            id: "gemini-cli",
            name: "Gemini CLI",
            subtitle: "~/.gemini/settings.json",
            icon: "command.square.fill",
            configPath: "~/.gemini/settings.json"
        ),
        MCPClientTarget(
            id: "cursor",
            name: "Cursor",
            subtitle: "~/.cursor/mcp.json",
            icon: "cursorarrow.rays",
            configPath: "~/.cursor/mcp.json"
        ),
        MCPClientTarget(
            id: "windsurf",
            name: "Windsurf",
            subtitle: "~/.codeium/windsurf/mcp_config.json",
            icon: "wind",
            configPath: "~/.codeium/windsurf/mcp_config.json"
        )
    ]

    var connectedClientIDs: Set<String> = []
    var statusMessage: String?

    var mcpBinaryPath: String {
        let bundleURL = Bundle.main.bundleURL
        let embeddedMCP = bundleURL.appendingPathComponent("Contents/MacOS/aegisdocs-mcp")
        if FileManager.default.isExecutableFile(atPath: embeddedMCP.path) {
            return embeddedMCP.path
        }
        let siblingMCP = bundleURL.deletingLastPathComponent().appendingPathComponent("aegisdocs-mcp")
        if FileManager.default.isExecutableFile(atPath: siblingMCP.path) {
            return siblingMCP.path
        }
        return "/Applications/AegisDocs.app/Contents/MacOS/aegisdocs-mcp"
    }

    init() {
        refreshStatuses()
    }

    func refreshStatuses() {
        var connected: Set<String> = []
        for client in clients {
            if isConnected(client) {
                connected.insert(client.id)
            }
        }
        connectedClientIDs = connected
    }

    func isConnected(_ client: MCPClientTarget) -> Bool {
        guard let data = try? Data(contentsOf: client.configURL),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let servers = root["mcpServers"] as? [String: Any] else {
            return false
        }
        return servers[Self.serverKey] != nil
    }

    func connect(_ client: MCPClientTarget) throws {
        let fm = FileManager.default
        let dir = client.configURL.deletingLastPathComponent()
        if !fm.fileExists(atPath: dir.path) {
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        }

        var root: [String: Any] = [:]
        if fm.fileExists(atPath: client.configURL.path),
           let data = try? Data(contentsOf: client.configURL),
           let parsed = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            root = parsed
        }

        var servers = root["mcpServers"] as? [String: Any] ?? [:]
        servers[Self.serverKey] = [
            "command": mcpBinaryPath,
            "args": [String]()
        ]
        root["mcpServers"] = servers

        let outData = try JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys])
        try outData.write(to: client.configURL, options: .atomic)
        refreshStatuses()
    }

    func remove(_ client: MCPClientTarget) throws {
        let fm = FileManager.default
        guard fm.fileExists(atPath: client.configURL.path),
              let data = try? Data(contentsOf: client.configURL),
              var root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              var servers = root["mcpServers"] as? [String: Any] else {
            refreshStatuses()
            return
        }

        servers.removeValue(forKey: Self.serverKey)
        root["mcpServers"] = servers

        let outData = try JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys])
        try outData.write(to: client.configURL, options: .atomic)
        refreshStatuses()
    }

    func connectAllDetected() -> Int {
        var count = 0
        for client in clients where client.isConfigDirInstalled && !connectedClientIDs.contains(client.id) {
            if (try? connect(client)) != nil {
                count += 1
            }
        }
        refreshStatuses()
        return count
    }

    func removeAll() -> Int {
        var count = 0
        for client in clients where connectedClientIDs.contains(client.id) {
            if (try? remove(client)) != nil {
                count += 1
            }
        }
        refreshStatuses()
        return count
    }
}

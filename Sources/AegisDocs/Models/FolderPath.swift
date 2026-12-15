import Foundation

/// Folder paths use "/" for sub-folders, e.g. "Backend/Auth". Comparisons are case-insensitive.
enum FolderPath {
    static func components(_ path: String) -> [String] {
        path.split(separator: "/").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    static func normalized(_ path: String) -> String { components(path).joined(separator: "/") }

    static func name(_ path: String) -> String { components(path).last ?? path }

    static func depth(_ path: String) -> Int { max(0, components(path).count - 1) }

    static func parent(_ path: String) -> String? {
        let c = components(path)
        return c.count > 1 ? c.dropLast().joined(separator: "/") : nil
    }

    /// True when `candidate` is `folder` itself or inside it.
    static func contains(_ folder: String, _ candidate: String?) -> Bool {
        guard let candidate else { return false }
        let f = normalized(folder).lowercased(), c = normalized(candidate).lowercased()
        return c == f || c.hasPrefix(f + "/")
    }

    static func replacingPrefix(_ old: String, with new: String, in path: String) -> String {
        guard contains(old, path) else { return path }
        let rest = components(path).dropFirst(components(old).count)
        return ([normalized(new)] + rest).joined(separator: "/")
    }

    /// Orders paths so children follow their parent ("A", "A/B", "A/C", "B").
    static func treeOrder(_ a: String, _ b: String) -> Bool {
        let ca = components(a).map { $0.lowercased() }, cb = components(b).map { $0.lowercased() }
        for (x, y) in zip(ca, cb) where x != y { return x.localizedStandardCompare(y) == .orderedAscending }
        return ca.count < cb.count
    }
}

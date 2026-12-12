import Foundation

struct GraphSnapshot {
    let nodes: [KnowledgeNode]
    let nodesByID: [String: KnowledgeNode]
    let edges: [KnowledgeEdge]
    let clusters: [KnowledgeCluster]
    let clustersByID: [String: KnowledgeCluster]

    static let empty = GraphSnapshot(nodes: [], nodesByID: [:], edges: [], clusters: [], clustersByID: [:])

    func outgoingEdges(from nodeID: String, includeImplicit: Bool = false) -> [KnowledgeEdge] {
        edges.filter { edge in
            if !includeImplicit && edge.isImplicit { return false }
            return edge.sourceID == nodeID
        }
    }

    func incomingEdges(to nodeID: String, includeImplicit: Bool = false) -> [KnowledgeEdge] {
        edges.filter { edge in
            if !includeImplicit && edge.isImplicit { return false }
            return edge.targetID == nodeID
        }
    }

    func connectedNodeIDs(around nodeID: String, depth: Int = 1, includeImplicit: Bool = true) -> Set<String> {
        guard nodesByID[nodeID] != nil else { return [] }
        var visited: Set<String> = [nodeID]
        var frontier: Set<String> = [nodeID]
        let maxDepth = max(1, min(depth, 4))

        for _ in 0..<maxDepth {
            var nextFrontier: Set<String> = []
            for edge in edges {
                if !includeImplicit && edge.isImplicit { continue }
                if frontier.contains(edge.sourceID) && !visited.contains(edge.targetID) {
                    visited.insert(edge.targetID)
                    nextFrontier.insert(edge.targetID)
                } else if frontier.contains(edge.targetID) && !visited.contains(edge.sourceID) {
                    visited.insert(edge.sourceID)
                    nextFrontier.insert(edge.sourceID)
                }
            }
            if nextFrontier.isEmpty { break }
            frontier = nextFrontier
        }
        return visited
    }

    func orphanNodes(includeImplicit: Bool = false) -> [KnowledgeNode] {
        var connected = Set<String>()
        for edge in edges {
            if !includeImplicit && edge.isImplicit { continue }
            connected.insert(edge.sourceID)
            connected.insert(edge.targetID)
        }
        return nodes.filter { !connected.contains($0.id) }
    }

    /// Nodes that have been superseded by a newer doc or MCP finding (`supersedes` edge pointing to them).
    func supersededByMap() -> [String: String] {
        var map: [String: String] = [:]
        for edge in edges where edge.relation == .supersedes {
            map[edge.targetID] = edge.sourceID
        }
        return map
    }

    /// Archify-style Upstream Reach: all nodes & edges this node depends on / links out to (BFS).
    func upstreamReach(from nodeID: String, includeImplicit: Bool = false) -> (nodes: Set<String>, edges: Set<String>) {
        guard nodesByID[nodeID] != nil else { return ([], []) }
        var visited: Set<String> = [nodeID]
        var traversedEdges: Set<String> = []
        var queue: [String] = [nodeID]
        var idx = 0
        while idx < queue.count {
            let current = queue[idx]
            idx += 1
            for edge in edges {
                if !includeImplicit && edge.isImplicit { continue }
                if edge.sourceID == current {
                    traversedEdges.insert(edge.id)
                    if !visited.contains(edge.targetID) {
                        visited.insert(edge.targetID)
                        queue.append(edge.targetID)
                    }
                }
            }
        }
        return (visited, traversedEdges)
    }

    /// Archify-style Downstream Reach: all nodes & edges impacted by / referencing this node (BFS).
    func downstreamReach(from nodeID: String, includeImplicit: Bool = false) -> (nodes: Set<String>, edges: Set<String>) {
        guard nodesByID[nodeID] != nil else { return ([], []) }
        var visited: Set<String> = [nodeID]
        var traversedEdges: Set<String> = []
        var queue: [String] = [nodeID]
        var idx = 0
        while idx < queue.count {
            let current = queue[idx]
            idx += 1
            for edge in edges {
                if !includeImplicit && edge.isImplicit { continue }
                if edge.targetID == current {
                    traversedEdges.insert(edge.id)
                    if !visited.contains(edge.sourceID) {
                        visited.insert(edge.sourceID)
                        queue.append(edge.sourceID)
                    }
                }
            }
        }
        return (visited, traversedEdges)
    }

    /// Archify-style Route Tracing: shortest undirected path between two nodes (returns ordered node path & edge IDs).
    func shortestRoute(from sourceID: String, to targetID: String, includeImplicit: Bool = true) -> (nodes: [String], edges: Set<String>)? {
        guard nodesByID[sourceID] != nil, nodesByID[targetID] != nil else { return nil }
        if sourceID == targetID { return ([sourceID], []) }

        var adjacency: [String: [(neighbor: String, edgeID: String)]] = [:]
        for edge in edges {
            if !includeImplicit && edge.isImplicit { continue }
            adjacency[edge.sourceID, default: []].append((edge.targetID, edge.id))
            adjacency[edge.targetID, default: []].append((edge.sourceID, edge.id))
        }

        var parent: [String: (prev: String, edgeID: String)] = [:]
        var visited: Set<String> = [sourceID]
        var queue: [String] = [sourceID]
        var idx = 0

        while idx < queue.count {
            let curr = queue[idx]
            idx += 1
            if curr == targetID { break }
            for (next, edgeID) in adjacency[curr] ?? [] {
                if !visited.contains(next) {
                    visited.insert(next)
                    parent[next] = (curr, edgeID)
                    queue.append(next)
                }
            }
        }

        guard parent[targetID] != nil else { return nil }
        var pathNodes: [String] = []
        var pathEdges: Set<String> = []
        var cursor: String? = targetID
        while let c = cursor {
            pathNodes.append(c)
            if let p = parent[c] {
                pathEdges.insert(p.edgeID)
                cursor = p.prev
            } else {
                cursor = nil
            }
        }
        return (pathNodes.reversed(), pathEdges)
    }
}

enum KnowledgeGraphEngine {
    /// Extracts `[[WikiLink]]` targets from Markdown text (supports `[[Title|Alias]]` and `[[Title#Heading]]`).
    static func extractWikiLinks(from text: String) -> [String] {
        guard text.contains("[[") else { return [] }
        let pattern = #"\[\[([^\[\]]+)\]\]"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let nsRange = NSRange(text.startIndex..., in: text)
        let matches = regex.matches(in: text, range: nsRange)
        var results: [String] = []
        var seen = Set<String>()

        for match in matches {
            guard match.numberOfRanges > 1,
                  let range = Range(match.range(at: 1), in: text) else { continue }
            let raw = String(text[range])
            let withoutAlias = raw.components(separatedBy: "|").first ?? raw
            let withoutHeading = withoutAlias.components(separatedBy: "#").first ?? withoutAlias
            let clean = withoutHeading.trimmingCharacters(in: .whitespacesAndNewlines)
            if !clean.isEmpty {
                let key = clean.lowercased()
                if !seen.contains(key) {
                    seen.insert(key)
                    results.append(clean)
                }
            }
        }
        return results
    }

    /// Extracts Obsidian-style inline `#tag` and `#nested/tag` from Markdown text, ignoring fenced code blocks, headings, and hex colors.
    static func extractInlineTags(from text: String) -> [String] {
        guard text.contains("#") else { return [] }
        // Strip fenced code blocks first so `#include` or hex colors inside code aren't treated as tags
        var cleaned = text
        if let codeRegex = try? NSRegularExpression(pattern: "(?s)```.*?```") {
            cleaned = codeRegex.stringByReplacingMatches(in: cleaned, range: NSRange(cleaned.startIndex..., in: cleaned), withTemplate: " ")
        }
        let pattern = #"(?:^|[\s,(])#([A-Za-z][A-Za-z0-9_\-/]{1,32})\b"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let matches = regex.matches(in: cleaned, range: NSRange(cleaned.startIndex..., in: cleaned))
        var tags: [String] = []
        var seen = Set<String>()
        for match in matches {
            guard match.numberOfRanges > 1,
                  let range = Range(match.range(at: 1), in: cleaned) else { continue }
            let raw = String(cleaned[range]).lowercased()
            // Skip pure hex-like 6-char tokens
            if raw.count == 6 && raw.allSatisfy({ $0.isHexDigit }) { continue }
            if !seen.contains(raw) {
                seen.insert(raw)
                tags.append(raw)
            }
        }
        return tags
    }

    static func buildSnapshot(
        items: [DocItem],
        learningPaths: [LearningPath],
        localFiles: [LocalDocFile],
        persistedLinks: [KnowledgeLink],
        clusteringMode: GraphClusteringMode = .autoCluster,
        includeSharedTagEdges: Bool = true
    ) -> GraphSnapshot {
        var rawNodes: [KnowledgeNode] = []
        var titleLookup: [String: String] = [:]

        // 1. DocItems
        for item in items {
            let nodeID = KnowledgeNodeID.doc(item.id)
            let kind: KnowledgeNodeKind
            switch item.kind {
            case .note: kind = .note
            case .url: kind = .docURL
            case .snippet: kind = .snippet
            case .cheatSheet: kind = .cheatSheet
            }
            let text = [item.title, item.subtitle, item.notesMarkdown, item.tags.joined(separator: " ")].joined(separator: "\n")
            let inlineTags = extractInlineTags(from: item.notesMarkdown)
            let mergedTags = Array(Set(item.tags.map { $0.lowercased() } + inlineTags)).sorted()
            let groupCategory = (item.folderName?.isEmpty == false) ? item.folderName! : item.category.rawValue
            let node = KnowledgeNode(
                id: nodeID,
                title: item.title,
                subtitle: item.subtitle.isEmpty ? groupCategory : item.subtitle,
                kind: kind,
                category: groupCategory,
                tags: mergedTags,
                searchableText: text
            )
            rawNodes.append(node)
            titleLookup[normalizeKey(item.title)] = nodeID
        }

        // 2. LearningPaths
        for path in learningPaths {
            let nodeID = KnowledgeNodeID.path(path.id)
            let lessonTexts = path.lessons.map { [$0.title, $0.contentMarkdown, $0.personalNotes].joined(separator: "\n") }.joined(separator: "\n")
            let mergedTags = Array(Set(path.tags + path.lessons.flatMap(\.tags))).sorted()
            let node = KnowledgeNode(
                id: nodeID,
                title: path.title,
                subtitle: path.subtitle.isEmpty ? "\(path.lessons.count) steps • \(path.level)" : path.subtitle,
                kind: .learningPath,
                category: path.category,
                tags: mergedTags,
                searchableText: [path.title, path.subtitle, lessonTexts].joined(separator: "\n")
            )
            rawNodes.append(node)
            titleLookup[normalizeKey(path.title)] = nodeID
        }

        // 3. LocalDocFiles (capped at 160 for fast interactive rendering)
        for file in localFiles.prefix(160) {
            let nodeID = KnowledgeNodeID.local(file.filePath)
            let fileName = URL(fileURLWithPath: file.filePath).deletingPathExtension().lastPathComponent
            let ext = file.fileExtension.lowercased()
            let fileText: String
            if ["md", "markdown", "txt"].contains(ext),
               let content = try? String(contentsOfFile: file.filePath, encoding: .utf8) {
                fileText = String(content.prefix(8000))
            } else {
                fileText = ""
            }
            let inlineTags = extractInlineTags(from: fileText)
            let mergedLocalTags = Array(Set([file.folderName.lowercased(), ext] + inlineTags)).sorted()
            let node = KnowledgeNode(
                id: nodeID,
                title: URL(fileURLWithPath: file.filePath).lastPathComponent,
                subtitle: "\(file.folderName) / \(file.relativePath)",
                kind: .localFile,
                category: file.folderName,
                tags: mergedLocalTags,
                searchableText: fileText
            )
            rawNodes.append(node)
            titleLookup[normalizeKey(node.title)] = nodeID
            titleLookup[normalizeKey(fileName)] = nodeID
        }

        var nodesByID = Dictionary(uniqueKeysWithValues: rawNodes.map { ($0.id, $0) })
        var edges: [KnowledgeEdge] = []
        var explicitEdgeKeys = Set<String>()

        // 4. Persisted explicit links
        for link in persistedLinks {
            guard nodesByID[link.sourceID] != nil,
                  nodesByID[link.targetID] != nil,
                  link.sourceID != link.targetID else { continue }
            let key = "\(link.sourceID)->\(link.targetID)::\(link.relation.rawValue)"
            guard !explicitEdgeKeys.contains(key) else { continue }
            explicitEdgeKeys.insert(key)
            edges.append(KnowledgeEdge(
                id: "link:\(link.id.uuidString)",
                persistedLinkID: link.id,
                sourceID: link.sourceID,
                targetID: link.targetID,
                relation: link.relation,
                note: link.note,
                sourceMCP: link.sourceMCP,
                isImplicit: false
            ))
        }

        // 5. Auto-parsed [[WikiLinks]]
        for node in rawNodes {
            let wikiTargets = extractWikiLinks(from: node.searchableText)
            for targetName in wikiTargets {
                let norm = normalizeKey(targetName)
                guard let targetID = titleLookup[norm], targetID != node.id else { continue }
                let pairKey = "\(node.id)->\(targetID)::wiki_link"
                guard !explicitEdgeKeys.contains(pairKey) else { continue }
                explicitEdgeKeys.insert(pairKey)
                edges.append(KnowledgeEdge(
                    id: "wiki:\(node.id)->\(targetID)",
                    persistedLinkID: nil,
                    sourceID: node.id,
                    targetID: targetID,
                    relation: .wikiLink,
                    note: "[[\(targetName)]]",
                    sourceMCP: nil,
                    isImplicit: false
                ))
            }
        }

        // 6. Implicit Shared-Tag Edges (connects docs that share specific tags without creating hairball)
        if includeSharedTagEdges {
            var tagToNodes: [String: [String]] = [:]
            for node in rawNodes {
                for tag in node.tags {
                    let clean = tag.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                    guard clean.count >= 2 else { continue }
                    tagToNodes[clean, default: []].append(node.id)
                }
            }

            var existingUndirected = Set<String>()
            for edge in edges {
                let pair = edge.sourceID < edge.targetID ? "\(edge.sourceID)|\(edge.targetID)" : "\(edge.targetID)|\(edge.sourceID)"
                existingUndirected.insert(pair)
            }

            for (tag, members) in tagToNodes where members.count >= 2 && members.count <= 14 {
                // Connect in a star/chain from the first member to keep graph readable and clustered
                let hub = members[0]
                for other in members.dropFirst() {
                    let pair = hub < other ? "\(hub)|\(other)" : "\(other)|\(hub)"
                    guard !existingUndirected.contains(pair) else { continue }
                    existingUndirected.insert(pair)
                    edges.append(KnowledgeEdge(
                        id: "tag:\(tag):\(pair)",
                        persistedLinkID: nil,
                        sourceID: hub,
                        targetID: other,
                        relation: .sharedTag,
                        note: "#\(tag)",
                        sourceMCP: nil,
                        isImplicit: true
                    ))
                }
            }
        }

        // 7. Compute node degrees
        var degreeCount: [String: Int] = [:]
        for edge in edges {
            degreeCount[edge.sourceID, default: 0] += edge.isImplicit ? 1 : 2
            degreeCount[edge.targetID, default: 0] += edge.isImplicit ? 1 : 2
        }
        for i in rawNodes.indices {
            rawNodes[i].degree = degreeCount[rawNodes[i].id, default: 0]
        }

        // 8. Compute Clusters
        let (clusteredNodes, clusters) = computeClusters(
            nodes: rawNodes,
            edges: edges,
            mode: clusteringMode
        )

        nodesByID = Dictionary(uniqueKeysWithValues: clusteredNodes.map { ($0.id, $0) })
        let clustersByID = Dictionary(uniqueKeysWithValues: clusters.map { ($0.id, $0) })

        return GraphSnapshot(
            nodes: clusteredNodes,
            nodesByID: nodesByID,
            edges: edges,
            clusters: clusters,
            clustersByID: clustersByID
        )
    }

    /// Suggests high-value links for a given node based on shared tags, category, and title mentions.
    static func suggestLinks(for nodeID: String, in snapshot: GraphSnapshot, limit: Int = 6) -> [LinkSuggestion] {
        guard let source = snapshot.nodesByID[nodeID] else { return [] }
        let alreadyConnected = snapshot.connectedNodeIDs(around: nodeID, depth: 1, includeImplicit: false)
        let sourceTags = Set(source.tags.map { $0.lowercased() })
        let sourceTextLower = source.searchableText.lowercased()

        var suggestions: [LinkSuggestion] = []
        for candidate in snapshot.nodes {
            guard candidate.id != nodeID, !alreadyConnected.contains(candidate.id) else { continue }
            var score = 0
            var reasons: [String] = []

            let candTitleLower = candidate.title.lowercased()
            if candTitleLower.count >= 4 && sourceTextLower.contains(candTitleLower) {
                score += 60
                reasons.append("Mentioned in text")
            }

            let candTags = Set(candidate.tags.map { $0.lowercased() })
            let shared = sourceTags.intersection(candTags)
            if !shared.isEmpty {
                score += shared.count * 22
                let tagPreview = shared.sorted().prefix(2).map { "#\($0)" }.joined(separator: ", ")
                reasons.append("Shared \(tagPreview)")
            }

            if !source.category.isEmpty && source.category.caseInsensitiveCompare(candidate.category) == .orderedSame {
                score += 10
                if reasons.isEmpty {
                    reasons.append("Same category (\(source.category))")
                }
            }

            // Offline Semantic Similarity via Apple NaturalLanguage + Cosine
            let sem = SemanticEngine.similarity(between: source.searchableText, and: candidate.searchableText)
            if sem >= 0.36 {
                let pct = Int((sem * 100).rounded())
                score += Int(sem * 55)
                reasons.append("Semantic match (\(pct)%)")
            }

            if score >= 20 {
                suggestions.append(LinkSuggestion(
                    sourceID: nodeID,
                    targetID: candidate.id,
                    targetTitle: candidate.title,
                    reason: reasons.joined(separator: " • "),
                    score: score
                ))
            }
        }

        return suggestions
            .sorted { lhs, rhs in
                if lhs.score != rhs.score { return lhs.score > rhs.score }
                return lhs.targetTitle < rhs.targetTitle
            }
            .prefix(limit)
            .map { $0 }
    }

    // MARK: - Clustering Algorithms

    private static func computeClusters(
        nodes: [KnowledgeNode],
        edges: [KnowledgeEdge],
        mode: GraphClusteringMode
    ) -> ([KnowledgeNode], [KnowledgeCluster]) {
        var updatedNodes = nodes
        var groups: [String: [Int]] = [:]

        switch mode {
        case .category:
            for (idx, node) in nodes.enumerated() {
                let key = node.category.isEmpty ? "General" : node.category
                groups[key, default: []].append(idx)
            }

        case .kind:
            for (idx, node) in nodes.enumerated() {
                groups[node.kind.displayName, default: []].append(idx)
            }

        case .tag:
            for (idx, node) in nodes.enumerated() {
                let key = node.tags.first.map { "#\($0)" } ?? "Untagged"
                groups[key, default: []].append(idx)
            }

        case .autoCluster:
            // Label Propagation community detection over explicit + implicit edges
            var adjacency: [String: [(neighbor: String, weight: Int)]] = [:]
            for edge in edges {
                let weight = edge.isImplicit ? 1 : 3
                adjacency[edge.sourceID, default: []].append((edge.targetID, weight))
                adjacency[edge.targetID, default: []].append((edge.sourceID, weight))
            }

            var labels: [String: String] = [:]
            for node in nodes {
                // Seed isolated nodes with category so similar docs form coherent clusters
                if adjacency[node.id]?.isEmpty ?? true {
                    labels[node.id] = "cat:\(node.category.isEmpty ? "General" : node.category)"
                } else {
                    labels[node.id] = node.id
                }
            }

            let orderedIDs = nodes.sorted { $0.degree > $1.degree }.map(\.id)
            for _ in 0..<8 {
                var changed = false
                for nodeID in orderedIDs {
                    guard let neighbors = adjacency[nodeID], !neighbors.isEmpty else { continue }
                    var scores: [String: Int] = [:]
                    for (neighbor, weight) in neighbors {
                        if let lbl = labels[neighbor] {
                            scores[lbl, default: 0] += weight
                        }
                    }
                    if let best = scores.max(by: { a, b in
                        if a.value != b.value { return a.value < b.value }
                        return a.key > b.key
                    })?.key, best != labels[nodeID] {
                        labels[nodeID] = best
                        changed = true
                    }
                }
                if !changed { break }
            }

            // Group indices by final community label and name each cluster after its dominant tag/category/hub
            var rawCommunities: [String: [Int]] = [:]
            for (idx, node) in nodes.enumerated() {
                let lbl = labels[node.id] ?? node.id
                rawCommunities[lbl, default: []].append(idx)
            }

            for (_, memberIndices) in rawCommunities {
                let clusterName = inferClusterName(indices: memberIndices, nodes: nodes)
                groups[clusterName, default: []].append(contentsOf: memberIndices)
            }
        }

        let sortedGroupKeys = groups.keys.sorted { lhs, rhs in
            let lCount = groups[lhs]?.count ?? 0
            let rCount = groups[rhs]?.count ?? 0
            if lCount != rCount { return lCount > rCount }
            return lhs < rhs
        }

        var clusters: [KnowledgeCluster] = []
        for (colorIdx, name) in sortedGroupKeys.enumerated() {
            guard let indices = groups[name], !indices.isEmpty else { continue }
            let clusterID = "cluster:\(name.lowercased())"
            for idx in indices {
                updatedNodes[idx].clusterID = clusterID
            }
            let memberNodes = indices.map { updatedNodes[$0] }
            let hub = memberNodes.max(by: { $0.degree < $1.degree })?.id
            clusters.append(KnowledgeCluster(
                id: clusterID,
                name: name,
                colorIndex: colorIdx,
                nodeIDs: memberNodes.map(\.id),
                hubNodeID: hub
            ))
        }

        return (updatedNodes, clusters)
    }

    private static func inferClusterName(indices: [Int], nodes: [KnowledgeNode]) -> String {
        let members = indices.map { nodes[$0] }
        // Prefer most common category if consistent, or top shared tag
        var categoryCounts: [String: Int] = [:]
        var tagCounts: [String: Int] = [:]
        for m in members {
            if !m.category.isEmpty {
                categoryCounts[m.category, default: 0] += 1
            }
            for tag in m.tags {
                let clean = tag.trimmingCharacters(in: .whitespacesAndNewlines)
                if clean.count >= 2 {
                    tagCounts[clean, default: 0] += 1
                }
            }
        }
        if let topTag = tagCounts.max(by: { $0.value < $1.value }), topTag.value >= 2 {
            if let topCat = categoryCounts.max(by: { $0.value < $1.value }), topCat.value >= members.count / 2 {
                if topCat.key.lowercased() == topTag.key.lowercased() {
                    return topCat.key
                }
                return "\(topCat.key) • #\(topTag.key)"
            }
            return "#\(topTag.key)"
        }
        if let topCat = categoryCounts.max(by: { $0.value < $1.value }) {
            return topCat.key
        }
        return members.first?.title ?? "General"
    }

    private static func normalizeKey(_ str: String) -> String {
        str.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }
}

import XCTest
@testable import AegisDocs

final class SharedVaultTests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("shared-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: root) }

    func testDocCreatedByCollaboratorIsAdoptedWithSameID() {
        let theirs = DocItem(title: "Their Note", kind: .snippet, category: .swift, code: "print(1)", notesMarkdown: "hello", tags: ["x"], folderName: "Team")
        MarkdownVault.export(items: [theirs], to: root)
        let result = MarkdownVault.scanForChanges(items: [], root: root)
        XCTAssertEqual(result.created.count, 1)
        let adopted = result.created[0]
        XCTAssertEqual(adopted.item.id, theirs.id, "same id so both machines refer to the same doc")
        XCTAssertFalse(adopted.removeFile, "a file that already has an id must stay")
        XCTAssertEqual(adopted.item.kind, .snippet)
        XCTAssertEqual(adopted.item.code, "print(1)")
        XCTAssertEqual(adopted.item.folderName, "Team")
    }

    func testLocalDeletionRemovesFileAndRemoteDeletionIsDetected() {
        let a = DocItem(title: "A", kind: .note, category: .other, notesMarkdown: "a")
        let b = DocItem(title: "B", kind: .note, category: .other, notesMarkdown: "b")
        MarkdownVault.export(items: [a, b], to: root)
        // Local delete of B removes its file.
        MarkdownVault.export(items: [a], to: root)
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.appendingPathComponent("Other/B.md").path))
        // On another machine that still has B, the missing file means "deleted elsewhere".
        let result = MarkdownVault.scanForChanges(items: [a, b], root: root, knownIDs: [a.id, b.id])
        XCTAssertEqual(result.deletedIDs, [b.id])
    }

    func testExportDoesNotResurrectRemotelyDeletedDoc() throws {
        let a = DocItem(title: "A", kind: .note, category: .other, notesMarkdown: "a")
        MarkdownVault.export(items: [a], to: root)
        try FileManager.default.removeItem(at: root.appendingPathComponent("Other/A.md")) // teammate deleted it
        MarkdownVault.export(items: [a], to: root, knownIDs: [a.id])
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.appendingPathComponent("Other/A.md").path))
    }

    func testSafetyBrakeNeverWipesVaultFromEmptyLibrary() {
        let docs = (0..<12).map { DocItem(title: "Doc \($0)", kind: .note, category: .other, notesMarkdown: "x") }
        MarkdownVault.export(items: docs, to: root)
        MarkdownVault.export(items: [], to: root)                 // e.g. library failed to load
        MarkdownVault.export(items: Array(docs.prefix(3)), to: root) // or lost most docs
        let files = (try? FileManager.default.contentsOfDirectory(atPath: root.appendingPathComponent("Other").path)) ?? []
        XCTAssertEqual(files.count, 12)
    }

    func testDuplicateFilesForOneDocBecomeConflict() throws {
        let doc = DocItem(title: "Plan", kind: .note, category: .other, notesMarkdown: "mine")
        MarkdownVault.export(items: [doc], to: root)
        var other = doc
        other.notesMarkdown = "theirs"
        try MarkdownVault.render(other).write(to: root.appendingPathComponent("Other/Plan 2.md"), atomically: true, encoding: .utf8)
        let result = MarkdownVault.scanForChanges(items: [doc], root: root)
        XCTAssertEqual(result.conflicts.count, 1)
        XCTAssertEqual(result.conflicts.first?.body, "theirs")
        XCTAssertTrue(result.updated.isEmpty, "the canonical file keeps our version")
    }

    func testMovedFileMovesDocToFolder() throws {
        var doc = DocItem(title: "Plan", kind: .note, category: .other, notesMarkdown: "x", folderName: "Inbox")
        doc.updatedAt = Date().addingTimeInterval(-60)
        MarkdownVault.export(items: [doc], to: root)
        let dest = root.appendingPathComponent("Projects/Alpha")
        try FileManager.default.createDirectory(at: dest, withIntermediateDirectories: true)
        try FileManager.default.moveItem(at: root.appendingPathComponent("Inbox/Plan.md"), to: dest.appendingPathComponent("Plan.md"))
        try MarkdownVault.render(doc).replacingOccurrences(of: "x", with: "x moved").write(to: dest.appendingPathComponent("Plan.md"), atomically: true, encoding: .utf8)
        let result = MarkdownVault.scanForChanges(items: [doc], root: root)
        XCTAssertEqual(result.updated.first?.folderName, "Projects/Alpha")
    }
}

final class GitSyncTests: XCTestCase {
    private var base: URL!
    private var remote: URL!

    override func setUpWithError() throws {
        try XCTSkipUnless(FileManager.default.isExecutableFile(atPath: GitSync.gitPath), "git not installed")
        base = FileManager.default.temporaryDirectory.appendingPathComponent("git-\(UUID().uuidString)")
        remote = base.appendingPathComponent("remote.git")
        try FileManager.default.createDirectory(at: remote, withIntermediateDirectories: true)
        XCTAssertTrue(GitSync.git(["init", "--bare", "-q", "-b", "main"], in: remote).ok)
    }

    override func tearDownWithError() throws { if let base { try? FileManager.default.removeItem(at: base) } }

    private func machine(_ name: String) -> URL {
        let dir = base.appendingPathComponent(name)
        XCTAssertNil(GitSync.prepare(dir, remote: remote.path))
        return dir
    }

    func testTwoPeopleShareEditsNewDocsAndDeletes() throws {
        let alice = machine("alice"), bob = machine("bob")

        // Alice writes two docs and syncs.
        let plan = DocItem(title: "Plan", kind: .note, category: .other, notesMarkdown: "v1")
        let old = DocItem(title: "Old", kind: .note, category: .other, notesMarkdown: "bye")
        MarkdownVault.export(items: [plan, old], to: alice)
        var out = GitSync.sync(alice, author: "Alice", hostLabel: "A")
        XCTAssertNil(out.error); XCTAssertTrue(out.pushed)

        // Bob joins with an empty library and receives both, with the same ids.
        out = GitSync.sync(bob, author: "Bob", hostLabel: "B")
        XCTAssertNil(out.error); XCTAssertTrue(out.pulled)
        var bobScan = MarkdownVault.scanForChanges(items: [], root: bob)
        XCTAssertEqual(Set(bobScan.created.map(\.item.id)), [plan.id, old.id])
        let bobItems = bobScan.created.map(\.item)
        let bobKnown = bobScan.presentIDs

        // Alice edits Plan and deletes Old.
        var planV2 = plan
        planV2.notesMarkdown = "v2 by Alice"
        planV2.updatedAt = Date()
        MarkdownVault.export(items: [planV2], to: alice)
        XCTAssertNil(GitSync.sync(alice, author: "Alice", hostLabel: "A").error)

        // Bob pulls: sees the edit and the deletion.
        XCTAssertNil(GitSync.sync(bob, author: "Bob", hostLabel: "B").error)
        bobScan = MarkdownVault.scanForChanges(items: bobItems.map { var i = $0; i.updatedAt = Date().addingTimeInterval(-3600); return i },
                                               root: bob, knownIDs: bobKnown)
        XCTAssertEqual(bobScan.updated.first?.notesMarkdown, "v2 by Alice")
        XCTAssertEqual(bobScan.deletedIDs, [old.id])
    }

    func testConcurrentEditKeepsOursAndReturnsTheirs() throws {
        let alice = machine("alice"), bob = machine("bob")
        let doc = DocItem(title: "Spec", kind: .note, category: .other, notesMarkdown: "base")
        MarkdownVault.export(items: [doc], to: alice)
        XCTAssertNil(GitSync.sync(alice, author: "Alice", hostLabel: "A").error)
        XCTAssertNil(GitSync.sync(bob, author: "Bob", hostLabel: "B").error)

        var a = doc; a.notesMarkdown = "Alice's change"; a.updatedAt = Date()
        var b = doc; b.notesMarkdown = "Bob's change"; b.updatedAt = Date().addingTimeInterval(1)
        MarkdownVault.export(items: [a], to: alice)
        MarkdownVault.export(items: [b], to: bob)
        XCTAssertNil(GitSync.sync(alice, author: "Alice", hostLabel: "A").error)

        let out = GitSync.sync(bob, author: "Bob", hostLabel: "B")
        XCTAssertNil(out.error)
        XCTAssertEqual(out.conflicts.count, 1)
        XCTAssertTrue(out.conflicts[0].theirs.contains("Alice's change"), "their version is handed back for review")
        let file = try String(contentsOf: bob.appendingPathComponent("Other/Spec.md"), encoding: .utf8)
        XCTAssertTrue(file.contains("Bob's change") && !file.contains("<<<<<<<"), "our version stays, no conflict markers")
        XCTAssertTrue(out.pushed, "the resolution is pushed so Alice converges")
    }

    func testUnreachableRemoteFailsCleanly() {
        let dir = base.appendingPathComponent("lonely")
        XCTAssertNil(GitSync.prepare(dir, remote: base.appendingPathComponent("missing.git").path))
        MarkdownVault.export(items: [DocItem(title: "X", kind: .note, category: .other, notesMarkdown: "x")], to: dir)
        let out = GitSync.sync(dir, author: "Me", hostLabel: "M")
        XCTAssertTrue(out.committed, "local work is committed even when offline")
        XCTAssertNotNil(out.error)
    }
}

final class SharedVaultRegressionTests: XCTestCase {
    private var root: URL!
    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("reg-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }
    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: root) }

    /// Each machine keeps its own path map; a shared map must never make one machine delete another's new docs.
    func testSharedFolderNeverDeletesTeammatesNewDocs() {
        let mapA = root.deletingLastPathComponent().appendingPathComponent("mapA-\(UUID().uuidString).json")
        let mapB = root.deletingLastPathComponent().appendingPathComponent("mapB-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: mapA); try? FileManager.default.removeItem(at: mapB) }
        let mine = DocItem(title: "Mine", kind: .note, category: .other, notesMarkdown: "a")
        let theirs = DocItem(title: "Theirs", kind: .note, category: .other, notesMarkdown: "b")
        MarkdownVault.export(items: [mine], to: root, mapURL: mapA)
        MarkdownVault.export(items: [mine, theirs], to: root, mapURL: mapB)   // teammate adds a doc
        MarkdownVault.export(items: [mine], to: root, mapURL: mapA)           // I export before importing it
        XCTAssertTrue(FileManager.default.fileExists(atPath: root.appendingPathComponent("Other/Theirs.md").path))
    }

    /// Different local timestamps for the same content must not make machines rewrite each other's files forever.
    func testNoRewritePingPongOnTimestampOnlyDifferences() {
        var a = DocItem(title: "Spec", kind: .note, category: .other, notesMarkdown: "same")
        a.updatedAt = Date(timeIntervalSince1970: 1_000)
        var b = a
        b.updatedAt = Date(timeIntervalSince1970: 2_000)
        XCTAssertEqual(MarkdownVault.export(items: [a], to: root), 1)
        XCTAssertEqual(MarkdownVault.export(items: [b], to: root), 0, "only the timestamp differs: no rewrite")
        XCTAssertEqual(MarkdownVault.export(items: [a], to: root), 0)
        b.notesMarkdown = "changed"
        XCTAssertEqual(MarkdownVault.export(items: [b], to: root), 1, "real changes are still written")
    }

    /// Files iCloud has not downloaded yet must not look like deletions.
    func testICloudPlaceholdersBlockDeletionDetection() throws {
        let a = DocItem(title: "A", kind: .note, category: .other, notesMarkdown: "a")
        let b = DocItem(title: "B", kind: .note, category: .other, notesMarkdown: "b")
        MarkdownVault.export(items: [a, b], to: root)
        try FileManager.default.removeItem(at: root.appendingPathComponent("Other/B.md"))
        try Data().write(to: root.appendingPathComponent("Other/.B.md.icloud"))
        let result = MarkdownVault.scanForChanges(items: [a, b], root: root, knownIDs: [a.id, b.id])
        XCTAssertTrue(result.deletedIDs.isEmpty)
        XCTAssertEqual(result.pendingDownloads.count, 1)
    }

    func testHiddenFoldersAreIgnored() throws {
        let hidden = root.appendingPathComponent(".obsidian")
        try FileManager.default.createDirectory(at: hidden, withIntermediateDirectories: true)
        try "# not a doc".write(to: hidden.appendingPathComponent("workspace.md"), atomically: true, encoding: .utf8)
        XCTAssertTrue(MarkdownVault.scanForChanges(items: [], root: root).created.isEmpty)
    }
}

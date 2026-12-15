import Foundation

/// Serverless collaboration over git: the Markdown vault is a git repo, GitHub/GitLab (or any remote) only stores it.
/// Conflict policy: the local version stays in the file; the collaborator's version is returned so the app can
/// offer it as a reviewable diff. Nothing is silently lost.
enum GitSync {
    struct Result: Sendable {
        var exitCode: Int32
        var output: String
        var error: String
        var ok: Bool { exitCode == 0 }
    }

    struct ConflictFile: Sendable {
        let path: String
        let theirs: String
    }

    struct Outcome: Sendable {
        var committed = false
        var pulled = false
        var pushed = false
        var conflicts: [ConflictFile] = []
        var error: String?
        var summary: String {
            if let error { return error }
            var parts: [String] = []
            if committed { parts.append("committed local changes") }
            if pulled { parts.append("pulled") }
            if pushed { parts.append("pushed") }
            if !conflicts.isEmpty { parts.append("\(conflicts.count) conflict\(conflicts.count == 1 ? "" : "s") to review") }
            return parts.isEmpty ? "Up to date" : parts.joined(separator: ", ").capitalizedFirst
        }
    }

    static var gitPath = "/usr/bin/git"

    @discardableResult
    static func git(_ args: [String], in dir: URL, timeout: TimeInterval = 90) -> Result {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: gitPath)
        p.arguments = ["-C", dir.path] + args
        var env = ProcessInfo.processInfo.environment
        env["GIT_TERMINAL_PROMPT"] = "0"                       // never hang on a credential prompt
        env["GIT_SSH_COMMAND"] = "ssh -o BatchMode=yes -o ConnectTimeout=15"
        env["LC_ALL"] = "C"
        p.environment = env
        let out = Pipe(), err = Pipe()
        p.standardOutput = out
        p.standardError = err
        do { try p.run() } catch { return Result(exitCode: -1, output: "", error: error.localizedDescription) }
        // Read pipes concurrently so large outputs never block the process.
        var outData = Data(), errData = Data()
        let group = DispatchGroup()
        group.enter(); DispatchQueue.global().async { outData = out.fileHandleForReading.readDataToEndOfFile(); group.leave() }
        group.enter(); DispatchQueue.global().async { errData = err.fileHandleForReading.readDataToEndOfFile(); group.leave() }
        let deadline = Date().addingTimeInterval(timeout)
        while p.isRunning && Date() < deadline { Thread.sleep(forTimeInterval: 0.05) }
        if p.isRunning { p.terminate(); return Result(exitCode: -2, output: "", error: "git \(args.first ?? "") timed out") }
        group.wait()
        return Result(exitCode: p.terminationStatus,
                      output: String(data: outData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "",
                      error: String(data: errData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "")
    }

    static func isRepo(_ dir: URL) -> Bool {
        FileManager.default.fileExists(atPath: dir.appendingPathComponent(".git").path)
    }

    static func currentBranch(_ dir: URL) -> String {
        let b = git(["rev-parse", "--abbrev-ref", "HEAD"], in: dir).output
        return b.isEmpty || b == "HEAD" ? "main" : b
    }

    /// Identity for commits: the user's git config if set, otherwise a neutral local identity.
    private static func identityArgs(_ dir: URL, author: String) -> [String] {
        let email = git(["config", "user.email"], in: dir).output
        let name = git(["config", "user.name"], in: dir).output
        var args: [String] = []
        if name.isEmpty { args += ["-c", "user.name=\(author.isEmpty ? "AegisDocs" : author)"] }
        if email.isEmpty { args += ["-c", "user.email=aegisdocs@localhost"] }
        return args
    }

    /// Makes `dir` a git repo pointing at `remote` (works for an empty or an existing remote).
    static func prepare(_ dir: URL, remote: String) -> String? {
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        if !isRepo(dir) {
            let r = git(["init", "-b", "main"], in: dir)
            if !r.ok { return "git init failed: \(r.error)" }
        }
        let cleanRemote = remote.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanRemote.isEmpty else { return nil }
        let existing = git(["remote", "get-url", "origin"], in: dir)
        let r = existing.ok
            ? (existing.output == cleanRemote ? Result(exitCode: 0, output: "", error: "") : git(["remote", "set-url", "origin", cleanRemote], in: dir))
            : git(["remote", "add", "origin", cleanRemote], in: dir)
        return r.ok ? nil : "Could not set remote: \(r.error)"
    }

    /// commit → pull (merge) → resolve conflicts (keep ours, return theirs) → push.
    static func sync(_ dir: URL, author: String, hostLabel: String) -> Outcome {
        var outcome = Outcome()
        guard isRepo(dir) else { outcome.error = "The vault is not a git repository yet."; return outcome }
        let id = identityArgs(dir, author: author)

        git(["add", "-A"], in: dir)
        if !git(["diff", "--cached", "--quiet"], in: dir).ok {
            let c = git(id + ["commit", "-q", "-m", "AegisDocs sync from \(hostLabel)"], in: dir)
            if !c.ok { outcome.error = "Commit failed: \(c.error)"; return outcome }
            outcome.committed = true
        }

        let hasRemote = git(["remote", "get-url", "origin"], in: dir).ok
        guard hasRemote else { return outcome }
        let branch = currentBranch(dir)

        let fetch = git(["fetch", "-q", "origin"], in: dir)
        if !fetch.ok { outcome.error = "Can't reach the remote: \(firstLine(fetch.error))"; return outcome }
        let remoteHasBranch = git(["rev-parse", "--verify", "-q", "origin/\(branch)"], in: dir).ok

        if remoteHasBranch {
            let before = git(["rev-parse", "HEAD"], in: dir).output
            let merge = git(id + ["merge", "--no-edit", "--allow-unrelated-histories", "origin/\(branch)"], in: dir)
            if !merge.ok {
                let unmerged = git(["diff", "--name-only", "--diff-filter=U"], in: dir).output
                    .components(separatedBy: "\n").filter { !$0.isEmpty }
                guard !unmerged.isEmpty else {
                    git(["merge", "--abort"], in: dir)
                    outcome.error = "Merge failed: \(firstLine(merge.error))"
                    return outcome
                }
                for path in unmerged {
                    let ours = git(["show", ":2:\(path)"], in: dir)
                    let theirs = git(["show", ":3:\(path)"], in: dir)
                    if ours.ok {
                        try? (ours.output + "\n").write(to: dir.appendingPathComponent(path), atomically: true, encoding: .utf8)
                        if theirs.ok { outcome.conflicts.append(ConflictFile(path: path, theirs: theirs.output)) }
                    } else if theirs.ok {
                        // Deleted here, edited there: keep their edit.
                        try? (theirs.output + "\n").write(to: dir.appendingPathComponent(path), atomically: true, encoding: .utf8)
                    }
                    git(["add", "--", path], in: dir)
                }
                let c = git(id + ["commit", "-q", "--no-edit"], in: dir)
                if !c.ok { outcome.error = "Could not finish the merge: \(firstLine(c.error))"; return outcome }
            }
            outcome.pulled = git(["rev-parse", "HEAD"], in: dir).output != before
        }

        let ahead = remoteHasBranch ? (Int(git(["rev-list", "--count", "origin/\(branch)..HEAD"], in: dir).output) ?? 0) : 1
        if ahead > 0 {
            let push = git(["push", "-q", "-u", "origin", branch], in: dir)
            if !push.ok { outcome.error = "Push failed: \(firstLine(push.error))"; return outcome }
            outcome.pushed = true
        }
        return outcome
    }

    private static func firstLine(_ s: String) -> String {
        s.components(separatedBy: "\n").first(where: { !$0.isEmpty && !$0.hasPrefix("hint:") }) ?? s
    }
}

private extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}

import Foundation
import JavaScriptCore

struct CodeRunResult: Sendable {
    let stdout: String
    let stderr: String
    let exitCode: Int32
    let timedOut: Bool
    let durationMs: Int
    let engineLabel: String

    var combinedOutput: String {
        var parts: [String] = []
        if !stdout.isEmpty { parts.append(stdout) }
        if !stderr.isEmpty { parts.append(stderr) }
        if timedOut { parts.append("⏱ Execution timed out after 10 seconds.") }
        if parts.isEmpty { return "(No output)" }
        return parts.joined(separator: "\n")
    }
}

enum RuntimeAvailability: Equatable {
    case available(engine: String)
    case missing(reason: String, installHint: String?, onlinePlaygroundURL: String?)
}

enum CodeRunnerService {
    static func onlinePlaygroundURL(for language: String) -> String? {
        switch language.lowercased() {
        case "swift": return "https://swiftfiddle.com/"
        case "kotlin": return "https://play.kotlinlang.org/"
        case "python", "python3", "py": return "https://www.programiz.com/python-programming/online-compiler/"
        case "javascript", "js", "node", "typescript": return "https://playcode.io/javascript"
        case "go": return "https://go.dev/play/"
        case "rust": return "https://play.rust-lang.org/"
        case "java": return "https://www.programiz.com/java-programming/online-compiler/"
        case "cpp", "c": return "https://godbolt.org/"
        default: return nil
        }
    }

    static func availability(for language: String) -> RuntimeAvailability {
        let lang = language.lowercased()
        switch lang {
        case "javascript", "js", "node":
            if firstExisting(["/opt/homebrew/bin/node", "/usr/local/bin/node", "/usr/bin/node"]) != nil {
                return .available(engine: "Node.js")
            }
            // Built into every macOS version — zero installer needed!
            return .available(engine: "macOS JavaScriptCore (Built-in)")

        case "bash", "sh", "zsh":
            if firstExisting(["/bin/zsh", "/bin/bash", "/bin/sh"]) != nil {
                return .available(engine: "macOS Shell (Built-in)")
            }
            return .missing(reason: "Shell runtime not found.", installHint: nil, onlinePlaygroundURL: nil)

        case "swift":
            if hasRealXcodeOrCLT() && firstExisting(["/usr/bin/swift", "/opt/homebrew/bin/swift"]) != nil {
                return .available(engine: "Swift")
            }
            return .missing(
                reason: "Swift requires Apple Command Line Tools (not installed on this Mac).",
                installHint: "xcode-select --install",
                onlinePlaygroundURL: onlinePlaygroundURL(for: "swift")
            )

        case "python", "python3", "py":
            if firstExisting(["/opt/homebrew/bin/python3", "/usr/local/bin/python3"]) != nil {
                return .available(engine: "Python 3")
            }
            if hasRealXcodeOrCLT() && firstExisting(["/usr/bin/python3"]) != nil {
                return .available(engine: "Python 3 (Apple CLT)")
            }
            return .missing(
                reason: "Python 3 is not installed on this Mac.",
                installHint: "xcode-select --install",
                onlinePlaygroundURL: onlinePlaygroundURL(for: "python")
            )

        case "kotlin":
            return .missing(
                reason: "Kotlin runs fastest in the official Kotlin Playground (no local JDK/kotlinc needed).",
                installHint: "brew install kotlin",
                onlinePlaygroundURL: onlinePlaygroundURL(for: "kotlin")
            )

        default:
            if let online = onlinePlaygroundURL(for: lang) {
                return .missing(
                    reason: "No local runner configured for '\(language)'.",
                    installHint: nil,
                    onlinePlaygroundURL: online
                )
            }
            return .missing(
                reason: "Local execution is not available for '\(language)'.",
                installHint: nil,
                onlinePlaygroundURL: nil
            )
        }
    }

    static func triggerCommandLineToolsInstall() {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/xcode-select")
        p.arguments = ["--install"]
        try? p.run()
    }

    static func run(code: String, language: String, timeoutSeconds: Double = 10.0) async -> CodeRunResult {
        let lang = language.lowercased()
        let start = Date()

        // Fast native built-in JavaScriptCore fallback when Node is absent
        if ["javascript", "js", "node"].contains(lang),
           firstExisting(["/opt/homebrew/bin/node", "/usr/local/bin/node", "/usr/bin/node"]) == nil {
            return runWithJavaScriptCore(code: code, start: start)
        }

        guard let (executable, ext, extraArgs, label) = resolveLocalProcessRuntime(for: lang) else {
            let status = availability(for: lang)
            let msg: String
            if case .missing(let reason, _, _) = status {
                msg = reason
            } else {
                msg = "Runtime for '\(language)' is not available on this Mac."
            }
            return CodeRunResult(
                stdout: "",
                stderr: msg,
                exitCode: 127,
                timedOut: false,
                durationMs: 0,
                engineLabel: language
            )
        }

        let tempFile = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("aegis_run_\(UUID().uuidString).\(ext)")

        do {
            try code.write(to: tempFile, atomically: true, encoding: .utf8)
        } catch {
            return CodeRunResult(
                stdout: "",
                stderr: "Failed to prepare temporary script: \(error.localizedDescription)",
                exitCode: 1,
                timedOut: false,
                durationMs: 0,
                engineLabel: label
            )
        }

        return await Task.detached(priority: .userInitiated) {
            runProcessSync(
                executable: executable,
                arguments: extraArgs + [tempFile.path],
                tempFile: tempFile,
                timeoutSeconds: timeoutSeconds,
                start: start,
                engineLabel: label
            )
        }.value
    }

    // MARK: - Built-in JavaScriptCore Engine (Works on EVERY Mac with Zero Installs)

    private static func runWithJavaScriptCore(code: String, start: Date) -> CodeRunResult {
        guard let context = JSContext() else {
            return CodeRunResult(stdout: "", stderr: "Failed to initialize JavaScriptCore.", exitCode: 1, timedOut: false, durationMs: 0, engineLabel: "JavaScriptCore")
        }

        var logs: [String] = []
        var jsError: String?

        context.exceptionHandler = { _, exception in
            jsError = exception?.toString() ?? "Unknown JavaScript error"
        }

        let logBlock: @convention(block) (JSValue) -> Void = { value in
            logs.append(value.toString() ?? "")
        }
        context.setObject(logBlock, forKeyedSubscript: "__aegisLog" as NSString)
        context.evaluateScript("""
        var console = {
            log: function() {
                var parts = [];
                for (var i = 0; i < arguments.length; i++) {
                    var arg = arguments[i];
                    parts.push(typeof arg === 'object' ? JSON.stringify(arg) : String(arg));
                }
                __aegisLog(parts.join(' '));
            },
            error: function() { console.log.apply(null, arguments); },
            warn: function() { console.log.apply(null, arguments); }
        };
        """)

        let resultVal = context.evaluateScript(code)
        if logs.isEmpty, jsError == nil, let val = resultVal, !val.isUndefined {
            logs.append(val.toString() ?? "")
        }

        let elapsed = Int(Date().timeIntervalSince(start) * 1000)
        return CodeRunResult(
            stdout: logs.joined(separator: "\n"),
            stderr: jsError ?? "",
            exitCode: jsError == nil ? 0 : 1,
            timedOut: false,
            durationMs: elapsed,
            engineLabel: "JavaScriptCore (Built-in)"
        )
    }

    // MARK: - Synchronous Process Runner (Zero Swift 6 Concurrency Warnings)

    private static func runProcessSync(
        executable: String,
        arguments: [String],
        tempFile: URL,
        timeoutSeconds: Double,
        start: Date,
        engineLabel: String
    ) -> CodeRunResult {
        defer { try? FileManager.default.removeItem(at: tempFile) }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments

        var env = ProcessInfo.processInfo.environment
        let defaultPath = "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
        env["PATH"] = env["PATH"].map { "\($0):\(defaultPath)" } ?? defaultPath
        process.environment = env

        let outPipe = Pipe()
        let errPipe = Pipe()
        process.standardOutput = outPipe
        process.standardError = errPipe

        do {
            try process.run()
        } catch {
            return CodeRunResult(
                stdout: "",
                stderr: "Failed to launch \(executable): \(error.localizedDescription)",
                exitCode: 1,
                timedOut: false,
                durationMs: Int(Date().timeIntervalSince(start) * 1000),
                engineLabel: engineLabel
            )
        }

        let sem = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in sem.signal() }

        let waitResult = sem.wait(timeout: .now() + timeoutSeconds)
        var didTimeout = false
        if waitResult == .timedOut {
            didTimeout = true
            process.terminate()
            _ = sem.wait(timeout: .now() + 1.0)
        }

        let outData = outPipe.fileHandleForReading.readDataToEndOfFile()
        let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
        let stdout = String(decoding: outData, as: UTF8.self).trimmingCharacters(in: .newlines)
        let stderr = String(decoding: errData, as: UTF8.self).trimmingCharacters(in: .newlines)

        return CodeRunResult(
            stdout: stdout,
            stderr: stderr,
            exitCode: didTimeout ? -1 : process.terminationStatus,
            timedOut: didTimeout,
            durationMs: Int(Date().timeIntervalSince(start) * 1000),
            engineLabel: engineLabel
        )
    }

    private static func firstExisting(_ candidates: [String]) -> String? {
        let fm = FileManager.default
        return candidates.first { fm.isExecutableFile(atPath: $0) }
    }

    /// Checks whether Xcode or Apple Command Line Tools are actually installed (avoiding macOS xcrun shims).
    private static func hasRealXcodeOrCLT() -> Bool {
        let fm = FileManager.default
        if fm.fileExists(atPath: "/Library/Developer/CommandLineTools/usr/bin/swift") ||
           fm.fileExists(atPath: "/Applications/Xcode.app/Contents/Developer/usr/bin/swift") {
            return true
        }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/xcode-select")
        p.arguments = ["-p"]
        p.standardOutput = Pipe()
        p.standardError = Pipe()
        do {
            try p.run()
            p.waitUntilExit()
            return p.terminationStatus == 0
        } catch {
            return false
        }
    }

    private static func resolveLocalProcessRuntime(for lang: String) -> (executable: String, ext: String, extraArgs: [String], label: String)? {
        switch lang {
        case "swift":
            guard hasRealXcodeOrCLT(), let bin = firstExisting(["/usr/bin/swift", "/opt/homebrew/bin/swift"]) else { return nil }
            return (bin, "swift", [], "Swift")
        case "python", "python3", "py":
            if let bin = firstExisting(["/opt/homebrew/bin/python3", "/usr/local/bin/python3"]) {
                return (bin, "py", [], "Python 3")
            }
            if hasRealXcodeOrCLT(), let bin = firstExisting(["/usr/bin/python3"]) {
                return (bin, "py", [], "Python 3")
            }
            return nil
        case "javascript", "js", "node":
            guard let bin = firstExisting(["/opt/homebrew/bin/node", "/usr/local/bin/node", "/usr/bin/node"]) else { return nil }
            return (bin, "js", [], "Node.js")
        case "bash", "sh":
            guard let bin = firstExisting(["/bin/bash", "/bin/sh"]) else { return nil }
            return (bin, "sh", [], "Bash")
        case "zsh":
            guard let bin = firstExisting(["/bin/zsh"]) else { return nil }
            return (bin, "zsh", [], "Zsh")
        default:
            return nil
        }
    }
}

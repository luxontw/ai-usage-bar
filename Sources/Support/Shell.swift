// Running command-line tools, with the PATH of the login shell.

import Darwin
import Foundation

// MARK: - Running helper processes

struct ProcessResult {
    var status: Int32
    var stdout: String
    var stderr: String
    var timedOut: Bool
}

func runProcess(_ executable: String,
                _ arguments: [String],
                environment: [String: String]? = nil,
                currentDirectory: URL? = nil,
                timeout: TimeInterval = 15) -> ProcessResult {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: executable)
    process.arguments = arguments
    if let environment = environment { process.environment = environment }
    if let currentDirectory = currentDirectory { process.currentDirectoryURL = currentDirectory }

    let outPipe = Pipe()
    let errPipe = Pipe()
    process.standardOutput = outPipe
    process.standardError = errPipe
    process.standardInput = FileHandle.nullDevice

    let outBuffer = LockedData()
    let errBuffer = LockedData()
    outPipe.fileHandleForReading.readabilityHandler = { handle in
        let chunk = handle.availableData
        if chunk.isEmpty { handle.readabilityHandler = nil } else { outBuffer.append(chunk) }
    }
    errPipe.fileHandleForReading.readabilityHandler = { handle in
        let chunk = handle.availableData
        if chunk.isEmpty { handle.readabilityHandler = nil } else { errBuffer.append(chunk) }
    }

    let finished = DispatchSemaphore(value: 0)
    process.terminationHandler = { _ in finished.signal() }

    do {
        try process.run()
    } catch {
        outPipe.fileHandleForReading.readabilityHandler = nil
        errPipe.fileHandleForReading.readabilityHandler = nil
        return ProcessResult(status: -1, stdout: "", stderr: error.localizedDescription, timedOut: false)
    }

    var timedOut = false
    if finished.wait(timeout: .now() + timeout) == .timedOut {
        timedOut = true
        process.terminate()
        if finished.wait(timeout: .now() + 2) == .timedOut {
            kill(process.processIdentifier, SIGKILL)
            _ = finished.wait(timeout: .now() + 2)
        }
    }
    // Give the pipe readers a moment to deliver the last bytes.
    Thread.sleep(forTimeInterval: 0.2)
    outPipe.fileHandleForReading.readabilityHandler = nil
    errPipe.fileHandleForReading.readabilityHandler = nil

    let status: Int32 = process.isRunning ? -2 : process.terminationStatus
    return ProcessResult(status: status,
                         stdout: String(decoding: outBuffer.value, as: UTF8.self),
                         stderr: String(decoding: errBuffer.value, as: UTF8.self),
                         timedOut: timedOut)
}

// MARK: - Login-shell PATH (apps started from Finder get a minimal PATH)

final class ShellEnvironment {
    static let shared = ShellEnvironment()
    private let lock = NSLock()
    private var cachedPath: String?

    var path: String {
        lock.lock()
        defer { lock.unlock() }
        if let cachedPath = cachedPath { return cachedPath }
        let computed = ShellEnvironment.computePath()
        cachedPath = computed
        return computed
    }

    var environment: [String: String] {
        var environment = ProcessInfo.processInfo.environment
        environment["PATH"] = path
        return environment
    }

    func which(_ name: String) -> String? {
        for directory in path.split(separator: ":") {
            let candidate = "\(directory)/\(name)"
            if FileManager.default.isExecutableFile(atPath: candidate) { return candidate }
        }
        let nvm = Paths.home.appendingPathComponent(".nvm/versions/node")
        if let versions = try? FileManager.default.contentsOfDirectory(atPath: nvm.path) {
            for version in versions.sorted(by: >) {
                let candidate = nvm.appendingPathComponent(version).appendingPathComponent("bin/\(name)").path
                if FileManager.default.isExecutableFile(atPath: candidate) { return candidate }
            }
        }
        return nil
    }

    private static func loginShell() -> String {
        if let entry = getpwuid(getuid()), let shell = entry.pointee.pw_shell {
            let value = String(cString: shell)
            if !value.isEmpty, FileManager.default.isExecutableFile(atPath: value) { return value }
        }
        return "/bin/zsh"
    }

    private static func computePath() -> String {
        let shell = loginShell()
        let startMarker = "__AIUB_PATH__"
        let endMarker = "__AIUB_END__"
        let result = runProcess(shell, ["-ilc", "printf '\(startMarker)%s\(endMarker)' \"$PATH\""], timeout: 8)
        var parts: [String] = []
        if let start = result.stdout.range(of: startMarker),
           let end = result.stdout.range(of: endMarker, range: start.upperBound..<result.stdout.endIndex) {
            parts = result.stdout[start.upperBound..<end.lowerBound].split(separator: ":").map(String.init)
        }
        let home = Paths.home.path
        let extras = ["\(home)/.local/bin", "\(home)/.claude/local", "\(home)/.homebrew/bin", "/opt/homebrew/bin",
                      "/usr/local/bin", "\(home)/.npm-global/bin", "\(home)/.bun/bin", "\(home)/.volta/bin",
                      "\(home)/bin", "/usr/bin", "/bin", "/usr/sbin", "/sbin"]
        for extra in extras where !parts.contains(extra) { parts.append(extra) }
        logLine("PATH from \(shell): \(parts.count) folders\(result.timedOut ? " (shell timed out)" : "")")
        return parts.joined(separator: ":")
    }
}

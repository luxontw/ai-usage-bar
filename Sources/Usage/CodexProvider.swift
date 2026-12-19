// Codex: weekly limit of the ChatGPT plan used by Codex.

import Darwin
import Foundation

/// Collects newline-delimited JSON-RPC messages from `codex app-server`.
final class JSONLineCollector {
    private let lock = NSLock()
    private var pending = Data()
    private var responses: [Int: [String: Any]] = [:]

    func append(_ chunk: Data) {
        lock.lock()
        pending.append(chunk)
        while let newline = pending.firstIndex(of: 0x0A) {
            let line = pending.subdata(in: pending.startIndex..<newline)
            pending.removeSubrange(pending.startIndex...newline)
            if let object = (try? JSONSerialization.jsonObject(with: line)) as? [String: Any],
               let id = jsonRPCID(object["id"]) {
                responses[id] = object
            }
        }
        lock.unlock()
    }

    func response(for id: Int) -> [String: Any]? {
        lock.lock()
        defer { lock.unlock() }
        return responses[id]
    }
}

final class CodexProvider {
    private let queue = DispatchQueue(label: "aiusagebar.codex")

    func fetch(_ completion: @escaping (Result<UsageSnapshot, Error>) -> Void) {
        queue.async {
            completion(self.fetchSync())
        }
    }

    func fetchSync() -> Result<UsageSnapshot, Error> {
        do {
            return .success(try fetchViaAppServer())
        } catch {
            logLine("Codex app-server: \(error.localizedDescription)")
            if let snapshot = CodexProvider.fetchFromSessionLogs() {
                logLine("Codex: using the latest local session log instead")
                return .success(snapshot)
            }
            return .failure(error)
        }
    }

    /// Asks Codex's own local server for the rate limits (Codex handles its own login refresh).
    private func fetchViaAppServer() throws -> UsageSnapshot {
        guard let codexPath = ShellEnvironment.shared.which("codex") else {
            throw AppError(localized("error.codexNotInstalled"))
        }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: codexPath)
        process.arguments = ["-s", "read-only", "-a", "never", "app-server"]
        var environment = ShellEnvironment.shared.environment
        environment["NO_COLOR"] = "1"
        process.environment = environment
        process.currentDirectoryURL = Paths.home

        let stdinPipe = Pipe()
        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        process.standardInput = stdinPipe
        process.standardOutput = stdoutPipe
        process.standardError = stderrPipe

        let collector = JSONLineCollector()
        let stderrText = LockedData(limit: 64_000)
        let wakeup = DispatchSemaphore(value: 0)
        stdoutPipe.fileHandleForReading.readabilityHandler = { handle in
            let chunk = handle.availableData
            if chunk.isEmpty {
                handle.readabilityHandler = nil
            } else {
                collector.append(chunk)
            }
            wakeup.signal()
        }
        stderrPipe.fileHandleForReading.readabilityHandler = { handle in
            let chunk = handle.availableData
            if chunk.isEmpty { handle.readabilityHandler = nil } else { stderrText.append(chunk) }
        }

        try process.run()
        defer {
            stdoutPipe.fileHandleForReading.readabilityHandler = nil
            stderrPipe.fileHandleForReading.readabilityHandler = nil
            try? stdinPipe.fileHandleForWriting.close()
            if process.isRunning {
                process.terminate()
                let pid = process.processIdentifier
                DispatchQueue.global().asyncAfter(deadline: .now() + 3) {
                    if kill(pid, 0) == 0 { kill(pid, SIGKILL) }
                }
            }
        }

        func send(_ message: [String: Any]) throws {
            var data = try JSONSerialization.data(withJSONObject: message)
            data.append(0x0A)
            try stdinPipe.fileHandleForWriting.write(contentsOf: data)
        }

        func waitForResponse(_ id: Int, timeout: TimeInterval) throws -> [String: Any] {
            let deadline = Date().addingTimeInterval(timeout)
            while true {
                if let response = collector.response(for: id) { return response }
                if !process.isRunning {
                    Thread.sleep(forTimeInterval: 0.3)
                    if let response = collector.response(for: id) { return response }
                    let detail = String(decoding: stderrText.tail(300), as: UTF8.self)
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                    let code = Int(process.terminationStatus)
                    throw AppError(detail.isEmpty ? localized("error.codexExited", code)
                                                  : localized("error.codexExitedDetail", code, detail))
                }
                let remaining = deadline.timeIntervalSinceNow
                if remaining <= 0 { throw AppError(localized("error.codexNoResponse")) }
                _ = wakeup.wait(timeout: .now() + min(remaining, 0.5))
            }
        }

        let clientInfo: [String: Any] = ["name": "aiusagebar", "version": "1.0.0"]
        try send(["id": 1, "method": "initialize", "params": ["clientInfo": clientInfo]])
        let initialized = try waitForResponse(1, timeout: 20)
        if let error = initialized["error"] as? [String: Any] {
            throw AppError(localized("error.codexInitializeFailed", error["message"] as? String ?? localized("error.unknown")))
        }
        let emptyParams: [String: Any] = [:]
        try send(["method": "initialized", "params": emptyParams])
        try send(["id": 2, "method": "account/rateLimits/read", "params": emptyParams])
        let response = try waitForResponse(2, timeout: 20)
        if let error = response["error"] as? [String: Any] {
            throw AppError(localized("error.codexReported", error["message"] as? String ?? localized("error.unknown")))
        }
        guard let result = response["result"] as? [String: Any],
              let limits = (result["rateLimits"] ?? result["rate_limits"]) as? [String: Any] else {
            throw AppError(localized("error.codexUnreadable"))
        }
        let now = Date()
        let rawWindows: [Any?] = [limits["primary"], limits["secondary"]]
        let windows = rawWindows.compactMap { CodexProvider.window(from: $0 as? [String: Any], reference: now) }
        guard !windows.isEmpty else {
            throw AppError(localized("error.codexNoWindows"))
        }
        let classified = CodexProvider.classify(windows)
        return UsageSnapshot(weekly: classified.weekly, session: classified.session, fetchedAt: now,
                             source: "Codex CLI")
    }

    static func window(from dictionary: [String: Any]?, reference: Date) -> UsageWindow? {
        guard let dictionary = dictionary else { return nil }
        guard let used = number(dictionary["usedPercent"]) ?? number(dictionary["used_percent"]) else { return nil }
        let minutes = number(dictionary["windowDurationMins"]) ?? number(dictionary["window_minutes"])
            ?? number(dictionary["windowMinutes"])
        var resetsAt: Date?
        if let epoch = number(dictionary["resetsAt"]) ?? number(dictionary["resets_at"]) ?? number(dictionary["reset_at"]) {
            resetsAt = Date(timeIntervalSince1970: epoch > 1e12 ? epoch / 1000 : epoch)
        } else if let text = (dictionary["resetsAt"] ?? dictionary["resets_at"]) as? String {
            resetsAt = parseISODate(text)
        } else if let seconds = number(dictionary["resets_in_seconds"]) ?? number(dictionary["resetsInSeconds"]) {
            resetsAt = reference.addingTimeInterval(seconds)
        }
        return UsageWindow(usedPercent: used, resetsAt: resetsAt, windowMinutes: minutes.map { Int($0) })
    }

    static func classify(_ windows: [UsageWindow]) -> (weekly: UsageWindow?, session: UsageWindow?) {
        var weekly: UsageWindow?
        var session: UsageWindow?
        for window in windows {
            guard let minutes = window.windowMinutes else { continue }
            if minutes >= 6 * 24 * 60 {
                if weekly == nil { weekly = window }
            } else if minutes <= 24 * 60 {
                if session == nil { session = window }
            }
        }
        if weekly == nil && session == nil {
            if windows.count >= 2 {
                session = windows[0]
                weekly = windows[1]
            } else if windows.count == 1 {
                weekly = windows[0]
            }
        }
        return (weekly, session)
    }

    /// Fallback: the newest `rate_limits` record that Codex wrote into its session logs.
    static func fetchFromSessionLogs() -> UsageSnapshot? {
        var roots: [URL] = []
        if let codexHome = ProcessInfo.processInfo.environment["CODEX_HOME"], !codexHome.isEmpty {
            roots.append(URL(fileURLWithPath: codexHome).appendingPathComponent("sessions"))
        }
        roots.append(Paths.home.appendingPathComponent(".codex/sessions"))

        var files: [(url: URL, modified: Date)] = []
        let keys: [URLResourceKey] = [.contentModificationDateKey]
        for root in roots {
            guard let enumerator = FileManager.default.enumerator(at: root, includingPropertiesForKeys: keys,
                                                                  options: [.skipsHiddenFiles]) else { continue }
            for case let url as URL in enumerator where url.pathExtension == "jsonl" {
                let modified = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
                files.append((url: url, modified: modified ?? .distantPast))
            }
        }
        files.sort { $0.modified > $1.modified }
        for file in files.prefix(10) {
            if let snapshot = parseRateLimits(fromLog: file.url) { return snapshot }
        }
        return nil
    }

    static func parseRateLimits(fromLog url: URL) -> UsageSnapshot? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        guard let size = try? handle.seekToEnd() else { return nil }
        let tailBytes: UInt64 = 2_000_000
        let start = size > tailBytes ? size - tailBytes : 0
        guard (try? handle.seek(toOffset: start)) != nil, let data = try? handle.readToEnd() else { return nil }
        let text = String(decoding: data, as: UTF8.self)
        for line in text.split(separator: "\n").reversed() where line.contains("rate_limits") {
            guard let object = (try? JSONSerialization.jsonObject(with: Data(line.utf8))) as? [String: Any],
                  let limits = findValue(forKey: "rate_limits", in: object) as? [String: Any] else { continue }
            var reference = Date()
            if let timestamp = object["timestamp"] as? String, let date = parseISODate(timestamp) {
                reference = date
            }
            let rawWindows: [Any?] = [limits["primary"], limits["secondary"]]
            let windows = rawWindows.compactMap { CodexProvider.window(from: $0 as? [String: Any], reference: reference) }
            guard !windows.isEmpty else { continue }
            let classified = classify(windows)
            return UsageSnapshot(weekly: classified.weekly, session: classified.session, fetchedAt: reference,
                                 source: localized("source.codexLocalLogs"))
        }
        return nil
    }
}

// Logging (never logs tokens).

import Foundation

/// Set in --diagnose mode: log lines then also go to standard output.
enum Diag {
    static var enabled = false
}

final class AppLog {
    static let shared = AppLog()
    static var tag = "app"
    let url: URL
    private let queue = DispatchQueue(label: "aiusagebar.log")
    private let formatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return formatter
    }()

    private init() {
        let fileManager = FileManager.default
        var isDirectory: ObjCBool = false
        if fileManager.fileExists(atPath: Paths.sourceDir.path, isDirectory: &isDirectory), isDirectory.boolValue {
            url = Paths.sourceDir.appendingPathComponent("app.log")
        } else {
            let logs = Paths.home.appendingPathComponent("Library/Logs", isDirectory: true)
            try? fileManager.createDirectory(at: logs, withIntermediateDirectories: true)
            url = logs.appendingPathComponent("AIUsageBar.log")
        }
        if let attributes = try? fileManager.attributesOfItem(atPath: url.path),
           let size = attributes[.size] as? NSNumber, size.intValue > 2_000_000 {
            try? fileManager.removeItem(at: url)
        }
    }

    func append(_ message: String) {
        queue.sync {
            let line = "[\(formatter.string(from: Date()))] [\(AppLog.tag)] \(message)\n"
            let data = Data(line.utf8)
            if let handle = try? FileHandle(forWritingTo: url) {
                _ = try? handle.seekToEnd()
                try? handle.write(contentsOf: data)
                try? handle.close()
            } else {
                try? data.write(to: url)
            }
            if Diag.enabled {
                try? FileHandle.standardOutput.write(contentsOf: data)
            }
        }
    }
}

func logLine(_ message: String) {
    AppLog.shared.append(message)
}

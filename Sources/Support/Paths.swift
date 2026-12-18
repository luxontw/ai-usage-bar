// Folders the app uses.

import Foundation

enum Paths {
    static let home: URL = FileManager.default.homeDirectoryForCurrentUser
    /// The folder the app was built from (build.sh writes it into Info.plist). The log (app.log)
    /// and custom logos (icons/) live there.
    static let sourceDir: URL = {
        if let path = Bundle.main.object(forInfoDictionaryKey: "AIUsageBarSourceDir") as? String, !path.isEmpty {
            return URL(fileURLWithPath: path, isDirectory: true)
        }
        return home.appendingPathComponent("Applications/AIUsageBar-src", isDirectory: true)
    }()
    static let supportDir: URL = {
        let url = home.appendingPathComponent("Library/Application Support/AIUsageBar", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }()
    static let probeDir: URL = {
        let url = supportDir.appendingPathComponent("claude-probe", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }()
}

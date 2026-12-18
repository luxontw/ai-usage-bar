// Folders the app uses.

import Foundation

enum Paths {
    static let home: URL = FileManager.default.homeDirectoryForCurrentUser
    /// The folder the app was built from (build.sh writes it into Info.plist). The log (app.log)
    /// and custom logos (icons/) live there. nil for the build downloaded from GitHub Releases,
    /// and when that folder is gone.
    static let sourceDir: URL? = {
        guard let path = Bundle.main.object(forInfoDictionaryKey: "AIUsageBarSourceDir") as? String,
              !path.isEmpty else { return nil }
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory), isDirectory.boolValue else {
            return nil
        }
        return URL(fileURLWithPath: path, isDirectory: true)
    }()
    static let supportDir: URL = {
        let url = home.appendingPathComponent("Library/Application Support/AIUsageBar", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }()
    /// Where custom logos (icons/) and icons.json are looked for, in order.
    static var logoFolders: [URL] {
        [sourceDir, supportDir].compactMap { $0 }
    }
    /// What each process shares with the other two (see SharedState).
    static let stateDir: URL = {
        let url = supportDir.appendingPathComponent("state", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }()
    static let probeDir: URL = {
        let url = supportDir.appendingPathComponent("claude-probe", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }()
}

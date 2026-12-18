// The three processes (main app and two helpers) and how they talk to each other.

import Foundation

/// The app runs as three processes so that macOS 27 and menu bar managers such as Thaw
/// treat each menu bar item as its own app (they group and hide items per app):
///   AIUsageBar.app                              → weather item, starts and watches the other two
///   AIUsageBar.app/Contents/Helpers/AIUsageBar Codex.app  → Codex item
///   AIUsageBar.app/Contents/Helpers/AIUsageBar Claude.app → Claude item
enum AppRole: String {
    case main
    case codex
    case claude

    static var current: AppRole {
        let identifier = Bundle.main.bundleIdentifier ?? ""
        if identifier == BundleIDs.codex { return .codex }
        if identifier == BundleIDs.claude { return .claude }
        return .main
    }
}

enum BundleIDs {
    static let main = "local.aiusagebar.app"
    static let codex = "local.aiusagebar.codex"
    static let claude = "local.aiusagebar.claude"
}

/// Messages between the three processes.
enum Signals {
    static let refresh = Notification.Name("local.aiusagebar.refresh")
    static let quitAll = Notification.Name("local.aiusagebar.quitAll")
}

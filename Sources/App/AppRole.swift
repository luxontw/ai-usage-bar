// The three processes (main app and two helpers) and how they talk to each other.

import Foundation

/// The app runs as three processes so that macOS 27 and menu bar managers such as Thaw
/// treat each menu bar item as its own app (they group and hide items per app):
///   AIUsageBar.app                              → weather item, starts and watches the other two
///   AIUsageBar.app/Contents/Helpers/AIUsageBar Codex.app  → Codex item
///   AIUsageBar.app/Contents/Helpers/AIUsageBar Claude.app → Claude item
/// (shown as "AI Usage Bar", "AI Usage Bar Codex" and "AI Usage Bar Claude").
enum AppRole: String, Codable, CaseIterable {
    case main
    case codex
    case claude

    static var current: AppRole {
        let identifier = Bundle.main.bundleIdentifier ?? ""
        if identifier == BundleIDs.codex { return .codex }
        if identifier == BundleIDs.claude { return .claude }
        return .main
    }

    var bundleIdentifier: String {
        switch self {
        case .main: return BundleIDs.main
        case .codex: return BundleIDs.codex
        case .claude: return BundleIDs.claude
        }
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
    /// A menu opened: the helpers update their usage if it is more than 2 minutes old.
    static let menuOpened = Notification.Name("local.aiusagebar.menuOpened")
    /// Open at Login was chosen in a helper's menu; only the main app can change it.
    static let toggleLoginItem = Notification.Name("local.aiusagebar.toggleLoginItem")
    /// An item was turned off or on in a helper's menu (userInfo: item, on); only the main app can change it.
    static let switchItem = Notification.Name("local.aiusagebar.switchItem")
}

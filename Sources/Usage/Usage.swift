// Usage readings shown by the Codex and Claude items.

import Foundation

struct UsageWindow: Codable {
    var usedPercent: Double
    var resetsAt: Date?
    var windowMinutes: Int?
}

struct UsageSnapshot: Codable {
    var weekly: UsageWindow?
    var session: UsageWindow?
    var fetchedAt: Date
    var source: String
}

/// What a Codex or Claude helper knows; shared with the other processes (see SharedState).
struct UsageState: Codable {
    var snapshot: UsageSnapshot?
    var lastError: String?
    var lastSuccess: Date?
    var isFetching = false

    /// Dim the menu bar number when the last good reading is more than 30 minutes old.
    var isStale: Bool {
        guard let lastSuccess = lastSuccess else { return true }
        return Date().timeIntervalSince(lastSuccess) > 30 * 60
    }
}

/// Used percentage shown in the menu bar (0 once the window has already reset).
func displayPercent(_ window: UsageWindow) -> Int {
    if let resetsAt = window.resetsAt, resetsAt < Date() { return 0 }
    let value = window.usedPercent.rounded()
    guard value.isFinite else { return 0 }
    return Int(min(100, max(0, value)))
}

func relativeDescription(_ date: Date) -> String {
    let seconds = max(0, Int(date.timeIntervalSinceNow))
    let days = seconds / 86_400
    let hours = (seconds % 86_400) / 3_600
    let minutes = (seconds % 3_600) / 60
    if days > 0 { return localized("duration.daysHours", days, hours) }
    if hours > 0 { return localized("duration.hoursMinutes", hours, minutes) }
    return localized("duration.minutes", max(minutes, 1))
}

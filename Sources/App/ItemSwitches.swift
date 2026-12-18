// Which of the three menu bar items are on: each section of the menu has "停用" or "啟用".

import Foundation

/// Kept by the main app in its own defaults. The helpers see it through WeatherState and ask
/// the main app to change it (Signals.switchItem). A helper that is off does not run at all;
/// the weather item that is off is hidden and does not fetch.
enum ItemSwitches {
    private static let key = "turnedOffItems"

    static var turnedOff: Set<AppRole> {
        Set((UserDefaults.standard.stringArray(forKey: key) ?? []).compactMap(AppRole.init(rawValue:)))
    }

    static func isOn(_ item: AppRole) -> Bool {
        !turnedOff.contains(item)
    }

    /// The last item that is on is not turned off, since no menu would be left to turn it back on:
    /// "停用" on it quits the app instead (see AppDelegate.switchItem).
    static func canTurnOff(_ item: AppRole, turnedOff: Set<AppRole>) -> Bool {
        !turnedOff.contains(item) && AppRole.allCases.count - turnedOff.count > 1
    }

    static func set(_ item: AppRole, on: Bool) {
        var items = turnedOff
        if on {
            items.remove(item)
        } else {
            items.insert(item)
        }
        UserDefaults.standard.set(items.map(\.rawValue).sorted(), forKey: key)
    }
}

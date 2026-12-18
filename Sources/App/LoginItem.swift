// Open at login.

import Foundation
import ServiceManagement

enum LoginItem {
    private static let preferenceKey = "openAtLogin"

    static var isEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }

    static func toggle() {
        do {
            if isEnabled {
                try SMAppService.mainApp.unregister()
                UserDefaults.standard.set(false, forKey: preferenceKey)
            } else {
                try SMAppService.mainApp.register()
                UserDefaults.standard.set(true, forKey: preferenceKey)
            }
            logLine("open at login: \(isEnabled ? "on" : "off")")
        } catch {
            logLine("open at login error: \(error.localizedDescription)")
        }
    }

    /// Re-registers after the app was moved (for example from ~/Applications to /Applications).
    static func restoreIfWanted() {
        guard UserDefaults.standard.bool(forKey: preferenceKey), !isEnabled else { return }
        do {
            try SMAppService.mainApp.register()
            logLine("open at login re-registered")
        } catch {
            logLine("open at login re-register error: \(error.localizedDescription)")
        }
    }
}

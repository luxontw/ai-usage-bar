// What each process knows, shared so that every item's menu shows the weather and both usages.

import AppKit

/// The weather item's state, kept by the main app.
struct WeatherState: Codable {
    var snapshot: WeatherSnapshot?
    var error: String?
    var isFetching = false
    /// Open at Login belongs to the main app; the helpers show it from here.
    var openAtLogin = false
    /// The items turned off from the menu (see ItemSwitches), also kept by the main app.
    var turnedOffItems: Set<AppRole> = []
}

/// Each process writes its own state to ~/Library/Application Support/AIUsageBar/state/<role>.json
/// whenever it changes, and a menu reads the other two when it opens. The file of a process that is
/// no longer running is ignored, so a menu never shows readings from an earlier session.
enum SharedState {
    private struct Envelope<Value: Codable>: Codable {
        var processID: Int32
        var value: Value
    }

    private static func url(for role: AppRole) -> URL {
        Paths.stateDir.appendingPathComponent("\(role.rawValue).json")
    }

    static func publish<Value: Codable>(_ value: Value, as role: AppRole) {
        let envelope = Envelope(processID: ProcessInfo.processInfo.processIdentifier, value: value)
        guard let data = try? JSONEncoder().encode(envelope) else { return }
        try? data.write(to: url(for: role), options: .atomic)
    }

    /// nil when that process is not running or has not written its state yet.
    static func read<Value: Codable>(_ type: Value.Type, from role: AppRole) -> Value? {
        guard let data = try? Data(contentsOf: url(for: role)),
              let envelope = try? JSONDecoder().decode(Envelope<Value>.self, from: data),
              let application = NSRunningApplication(processIdentifier: envelope.processID),
              !application.isTerminated, application.bundleIdentifier == role.bundleIdentifier else { return nil }
        return envelope.value
    }
}

// Claude: weekly limit of the Claude plan, via Claude Code's login.

import Foundation

final class ClaudeProvider {
    private let queue = DispatchQueue(label: "aiusagebar.claude")
    private var lastRefreshAttempt = Date.distantPast

    struct Credentials {
        let accessToken: String
        let expiresAt: Date?
    }

    func fetch(_ completion: @escaping (Result<UsageSnapshot, Error>) -> Void) {
        queue.async {
            completion(self.fetchSync())
        }
    }

    func fetchSync() -> Result<UsageSnapshot, Error> {
        do {
            return .success(try fetchUsage(allowRefresh: true))
        } catch {
            return .failure(error)
        }
    }

    /// Reads Claude Code's own login (macOS Keychain item "Claude Code-credentials").
    /// The token stays in memory only and is sent to api.anthropic.com only.
    func readCredentials() -> Credentials? {
        var raw: String?
        let result = runProcess("/usr/bin/security", ["find-generic-password", "-s", "Claude Code-credentials", "-w"],
                                timeout: 30)
        if result.status == 0 {
            raw = result.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
        } else {
            logLine("Claude keychain read failed (status \(result.status))")
        }
        if raw?.isEmpty ?? true {
            let file = Paths.home.appendingPathComponent(".claude/.credentials.json")
            raw = try? String(contentsOf: file, encoding: .utf8)
        }
        guard var text = raw, !text.isEmpty else { return nil }
        if !text.hasPrefix("{"), let decoded = ClaudeProvider.decodeHex(text) { text = decoded }
        guard let data = text.data(using: .utf8),
              let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let oauth = object["claudeAiOauth"] as? [String: Any],
              let token = oauth["accessToken"] as? String, !token.isEmpty else { return nil }
        var expiresAt: Date?
        if let epoch = number(oauth["expiresAt"]) {
            expiresAt = Date(timeIntervalSince1970: epoch > 1e12 ? epoch / 1000 : epoch)
        }
        return Credentials(accessToken: token, expiresAt: expiresAt)
    }

    static func decodeHex(_ text: String) -> String? {
        let hex = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard hex.count % 2 == 0, !hex.isEmpty, hex.allSatisfy({ $0.isHexDigit }) else { return nil }
        var bytes: [UInt8] = []
        bytes.reserveCapacity(hex.count / 2)
        var index = hex.startIndex
        while index < hex.endIndex {
            let next = hex.index(index, offsetBy: 2)
            guard let byte = UInt8(hex[index..<next], radix: 16) else { return nil }
            bytes.append(byte)
            index = next
        }
        return String(bytes: bytes, encoding: .utf8)
    }

    private func fetchUsage(allowRefresh: Bool) throws -> UsageSnapshot {
        guard var credentials = readCredentials() else {
            throw AppError(localized("error.claudeNoLogin"))
        }
        if let expiresAt = credentials.expiresAt, expiresAt < Date().addingTimeInterval(60) {
            logLine("Claude token expired at \(expiresAt)")
            if allowRefresh, refreshViaClaudeCode(), let renewed = readCredentials() {
                credentials = renewed
            } else {
                throw AppError(localized("error.claudeLoginExpired"))
            }
        }
        guard let url = URL(string: "https://api.anthropic.com/api/oauth/usage") else {
            throw AppError(localized("error.badURL"))
        }
        let response = HTTP.get(url, headers: [
            "Authorization": "Bearer \(credentials.accessToken)",
            "anthropic-beta": "oauth-2025-04-20",
            "Accept": "application/json",
            "Content-Type": "application/json",
            "User-Agent": "claude-cli/2.1.0 (external, cli)",
        ])
        if response.status == 401 {
            if allowRefresh, refreshViaClaudeCode() {
                return try fetchUsage(allowRefresh: false)
            }
            throw AppError(localized("error.claudeUnauthorized"))
        }
        if response.status == 429 {
            throw AppError(localized("error.claudeRateLimited"))
        }
        guard response.status == 200, let data = response.data else {
            throw AppError(localized("error.claudeFailed", response.status, response.error ?? ""))
        }
        guard let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            throw AppError(localized("error.claudeUnreadable"))
        }
        func window(_ key: String, minutes: Int) -> UsageWindow? {
            guard let dictionary = object[key] as? [String: Any],
                  let used = number(dictionary["utilization"]) else { return nil }
            var resetsAt: Date?
            if let text = dictionary["resets_at"] as? String { resetsAt = parseISODate(text) }
            return UsageWindow(usedPercent: used, resetsAt: resetsAt, windowMinutes: minutes)
        }
        return UsageSnapshot(weekly: window("seven_day", minutes: 7 * 24 * 60),
                             session: window("five_hour", minutes: 5 * 60),
                             fetchedAt: Date(),
                             source: "Claude Code")
    }

    /// Never refreshes the token itself (Claude Code rotates refresh tokens and owns them).
    /// Instead it lets Claude Code refresh its own login, at most once every 15 minutes.
    private func refreshViaClaudeCode() -> Bool {
        guard Date().timeIntervalSince(lastRefreshAttempt) > 15 * 60 else {
            logLine("Claude refresh skipped (tried less than 15 minutes ago)")
            return false
        }
        lastRefreshAttempt = Date()
        guard let claudePath = ShellEnvironment.shared.which("claude") else {
            logLine("claude CLI not found; cannot refresh the login")
            return false
        }
        var environment = ShellEnvironment.shared.environment
        environment["DISABLE_AUTOUPDATER"] = "1"
        for key in Array(environment.keys) where key.hasPrefix("ANTHROPIC_") {
            environment.removeValue(forKey: key)
        }
        let status = runProcess(claudePath, ["auth", "status", "--json"], environment: environment,
                                currentDirectory: Paths.probeDir, timeout: 30)
        logLine("claude auth status exit \(status.status)")
        if tokenIsFresh() {
            logLine("Claude login refreshed (auth status)")
            return true
        }
        ClaudeTerminalProbe.run(claudePath: claudePath, environment: environment)
        if tokenIsFresh() {
            logLine("Claude login refreshed (short Claude Code session)")
            return true
        }
        logLine("Claude login still expired after refresh attempts")
        return false
    }

    private func tokenIsFresh() -> Bool {
        guard let credentials = readCredentials() else { return false }
        guard let expiresAt = credentials.expiresAt else { return true }
        return expiresAt > Date().addingTimeInterval(60)
    }
}

// Diagnose mode: run by build.sh after each install; prints no secrets.

import AppKit

@MainActor
enum Diagnostics {
    static func run(previewPath: String?) {
        _ = NSApplication.shared
        let base = menuBarFontSize()
        logLine("== AI Usage Bar diagnose ==")
        logLine("macOS \(ProcessInfo.processInfo.operatingSystemVersionString)")
        logLine("app at \(Bundle.main.bundlePath)")
        logLine("menu bar font \(base) pt, status bar thickness \(NSStatusBar.system.thickness)")
        for (index, screen) in NSScreen.screens.enumerated() {
            logLine("screen \(index): \(Int(screen.frame.width))x\(Int(screen.frame.height)) pt, scale \(screen.backingScaleFactor), safe-area top \(screen.safeAreaInsets.top)")
        }
        logLine("codex: \(ShellEnvironment.shared.which("codex") ?? "not found")")
        logLine("claude: \(ShellEnvironment.shared.which("claude") ?? "not found")")
        let codexLogo = LogoLoader.load("codex")
        let claudeLogo = LogoLoader.load("claude")
        logLine("logo codex: \(describe(codexLogo)); logo claude: \(describe(claudeLogo))")

        if let previewPath = previewPath {
            let sample = [
                Renderer.weatherImage(symbol: "cloud.fill", text: "22°C", dimmed: false, base: base),
                Renderer.usageImage(logo: codexLogo, fallbackSymbol: "o.circle", label: "Weekly", value: "73%",
                                    dimmed: false, base: base),
                Renderer.usageImage(logo: claudeLogo, fallbackSymbol: "c.circle", label: "Weekly", value: "100%",
                                    dimmed: false, base: base),
            ]
            Renderer.writePreview(items: sample, to: URL(fileURLWithPath: previewPath), base: base)
            let sizes = sample.map { "\(Int($0.size.width))x\(Int($0.size.height))" }.joined(separator: ", ")
            logLine("sample preview written (\(sizes) pt)")
        }

        var liveItems: [NSImage] = []
        switch WeatherProvider.fetchWeather(location: nil, place: nil) {
        case .success(let weather):
            logLine("weather OK: \(weather.temperature)°C, code \(weather.code), day \(weather.isDay), \(weather.place ?? "?") (\(weather.locationSource))")
            liveItems.append(Renderer.weatherImage(symbol: Weather.symbolName(code: weather.code, isDay: weather.isDay),
                                                   text: "\(Int(weather.temperature.rounded()))°C", dimmed: false, base: base))
        case .failure(let error):
            logLine("weather FAILED: \(error.localizedDescription)")
        }

        let codexResult = CodexProvider().fetchSync()
        report("Codex", codexResult)
        if case .success(let snapshot) = codexResult, let weekly = snapshot.weekly {
            liveItems.append(Renderer.usageImage(logo: codexLogo, fallbackSymbol: "o.circle", label: "Weekly",
                                                 value: "\(displayPercent(weekly))%", dimmed: false, base: base))
        }
        let claudeResult = ClaudeProvider().fetchSync()
        report("Claude", claudeResult)
        if case .success(let snapshot) = claudeResult, let weekly = snapshot.weekly {
            liveItems.append(Renderer.usageImage(logo: claudeLogo, fallbackSymbol: "c.circle", label: "Weekly",
                                                 value: "\(displayPercent(weekly))%", dimmed: false, base: base))
        }
        if let previewPath = previewPath, !liveItems.isEmpty {
            let livePath = (previewPath as NSString).deletingPathExtension + "-live.png"
            Renderer.writePreview(items: liveItems, to: URL(fileURLWithPath: livePath), base: base)
            logLine("live preview written")
        }
        logLine("== diagnose done ==")
    }

    static func report(_ name: String, _ result: Result<UsageSnapshot, Error>) {
        switch result {
        case .success(let snapshot):
            logLine("\(name) OK (\(snapshot.source)): weekly \(describe(snapshot.weekly)); 5h \(describe(snapshot.session))")
        case .failure(let error):
            logLine("\(name) FAILED: \(error.localizedDescription)")
        }
    }

    static func describe(_ window: UsageWindow?) -> String {
        guard let window = window else { return "n/a" }
        var text = String(format: "%.1f%% used", window.usedPercent)
        if let minutes = window.windowMinutes { text += ", \(minutes)-minute window" }
        if let resetsAt = window.resetsAt { text += ", resets \(resetsAt)" }
        return text
    }

    static func describe(_ image: NSImage?) -> String {
        guard let image = image else { return "none (placeholder symbol)" }
        return "\(Int(image.size.width))x\(Int(image.size.height))"
    }
}

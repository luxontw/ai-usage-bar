// The menu bar item of this process and its menu; in the main app also the helpers.

import AppKit

/// One menu bar item per process (see AppRole): the main app shows the weather and keeps
/// the Codex and Claude helpers running; each helper shows its own usage item.
/// All three items open the same menu: each process shares its state (see SharedState).
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let role = AppRole.current
    private var statusItem: NSStatusItem?

    private let codexProvider = CodexProvider()
    private let claudeProvider = ClaudeProvider()
    private let weatherProvider = WeatherProvider()

    private let hoverTip = HoverTip()
    private var usageState = UsageState()
    private var lastUsageAttempt: Date?
    private var weatherState = WeatherState()

    private var logo: NSImage?
    private var timers: [Timer] = []
    private var isQuitting = false
    private var helperRestarts: [String: [Date]] = [:]

    private typealias Helper = (role: AppRole, identifier: String, file: String)
    private static let helpers: [Helper] = [
        (role: .claude, identifier: BundleIDs.claude, file: "AIUsageBar Claude.app"),
        (role: .codex, identifier: BundleIDs.codex, file: "AIUsageBar Codex.app"),
    ]

    /// What turning an item off or on from its section title does.
    private struct ItemSwitch {
        var item: AppRole
        var on: Bool
    }

    private let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = AppLanguage.locale
        formatter.dateFormat = "HH:mm"
        return formatter
    }()

    private let resetFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = AppLanguage.locale
        formatter.dateFormat = localized("format.resetTime")
        return formatter
    }()

    // MARK: Start and stop

    func applicationDidFinishLaunching(_ notification: Notification) {
        if let identifier = Bundle.main.bundleIdentifier,
           NSRunningApplication.runningApplications(withBundleIdentifier: identifier).count > 1 {
            logLine("already running; quitting this copy")
            NSApp.terminate(nil)
            return
        }
        let distributed = DistributedNotificationCenter.default()
        distributed.addObserver(self, selector: #selector(refreshRequested(_:)), name: Signals.refresh, object: nil)
        distributed.addObserver(self, selector: #selector(quitRequested(_:)), name: Signals.quitAll, object: nil)
        distributed.addObserver(self, selector: #selector(menuOpenedSomewhere(_:)), name: Signals.menuOpened, object: nil)
        if role == .main {
            distributed.addObserver(self, selector: #selector(loginItemToggleRequested(_:)),
                                    name: Signals.toggleLoginItem, object: nil)
            distributed.addObserver(self, selector: #selector(itemSwitchRequested(_:)),
                                    name: Signals.switchItem, object: nil)
        }
        let workspace = NSWorkspace.shared.notificationCenter
        workspace.addObserver(self, selector: #selector(systemDidWake(_:)),
                              name: NSWorkspace.didWakeNotification, object: nil)
        workspace.addObserver(self, selector: #selector(otherApplicationQuit(_:)),
                              name: NSWorkspace.didTerminateApplicationNotification, object: nil)

        switch role {
        case .main:
            LoginItem.restoreIfWanted()
            // A new menu bar item appears to the left of the existing ones, so the helpers start
            // first (Claude, then Codex) and the weather item comes last, on the left.
            startHelpers(Self.helpers.filter { ItemSwitches.isOn($0.role) }) { [weak self] in
                self?.startWeatherItem()
            }
        case .codex, .claude:
            startUsageItem()
        }
        logLine("started (menu bar font \(menuBarFontSize()) pt)")
    }

    func applicationWillTerminate(_ notification: Notification) {
        isQuitting = true
        if role == .main { terminateHelpers() }
    }

    private func startWeatherItem() {
        if ItemSwitches.isOn(.main) {
            showWeatherItem()
        }
        render()
        refreshWeather()
        timers.append(Timer.scheduledTimer(timeInterval: 900, target: self, selector: #selector(periodicRefresh),
                                           userInfo: nil, repeats: true))
        timers.append(Timer.scheduledTimer(timeInterval: 60, target: self, selector: #selector(minuteTick),
                                           userInfo: nil, repeats: true))
    }

    private func startUsageItem() {
        logo = LogoLoader.load(role == .codex ? "codex" : "claude")
        statusItem = makeStatusItem(autosaveName: role == .codex ? "AIUsageBar.codex" : "AIUsageBar.claude")
        render()
        refreshUsage()
        timers.append(Timer.scheduledTimer(timeInterval: 300, target: self, selector: #selector(periodicRefresh),
                                           userInfo: nil, repeats: true))
        timers.append(Timer.scheduledTimer(timeInterval: 60, target: self, selector: #selector(minuteTick),
                                           userInfo: nil, repeats: true))
        // A helper never outlives the main app.
        timers.append(Timer.scheduledTimer(timeInterval: 20, target: self, selector: #selector(checkMainApp),
                                           userInfo: nil, repeats: true))
    }

    private func startHelpers(_ helpers: [Helper], then done: @escaping () -> Void) {
        guard let first = helpers.first else {
            done()
            return
        }
        let rest = Array(helpers.dropFirst())
        startHelper(identifier: first.identifier, file: first.file) { [weak self] in
            self?.startHelpers(rest, then: done)
        }
    }

    private func startHelper(identifier: String, file: String, then done: @escaping () -> Void) {
        if !NSRunningApplication.runningApplications(withBundleIdentifier: identifier).isEmpty {
            done()
            return
        }
        let url = Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/\(file)", isDirectory: true)
        guard FileManager.default.fileExists(atPath: url.path) else {
            logLine("helper missing: \(url.path)")
            done()
            return
        }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = false
        configuration.addsToRecentItems = false
        configuration.createsNewApplicationInstance = false
        NSWorkspace.shared.openApplication(at: url, configuration: configuration) { _, error in
            if let error = error {
                logLine("could not start \(file): \(error.localizedDescription)")
            }
            // Give the helper time to put its item in the menu bar before the next one starts.
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                done()
            }
        }
    }

    private func terminateHelpers() {
        for helper in Self.helpers {
            for application in NSRunningApplication.runningApplications(withBundleIdentifier: helper.identifier) {
                application.terminate()
            }
        }
    }

    @objc private func otherApplicationQuit(_ notification: Notification) {
        guard let application = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
              let identifier = application.bundleIdentifier else { return }
        switch role {
        case .main:
            guard !isQuitting, let helper = Self.helpers.first(where: { $0.identifier == identifier }),
                  ItemSwitches.isOn(helper.role) else { return }
            // Restart a helper that stopped on its own, at most 3 times in 10 minutes.
            let now = Date()
            var recent = (helperRestarts[identifier] ?? []).filter { now.timeIntervalSince($0) < 600 }
            guard recent.count < 3 else {
                logLine("\(helper.file) keeps stopping; not restarting it")
                return
            }
            recent.append(now)
            helperRestarts[identifier] = recent
            logLine("\(helper.file) stopped; restarting it")
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
                guard let self = self, !self.isQuitting else { return }
                self.startHelper(identifier: helper.identifier, file: helper.file) {}
            }
        case .codex, .claude:
            if identifier == BundleIDs.main {
                NSApp.terminate(nil)
            }
        }
    }

    @objc private func checkMainApp() {
        if NSRunningApplication.runningApplications(withBundleIdentifier: BundleIDs.main).isEmpty {
            logLine("main app is not running; quitting")
            NSApp.terminate(nil)
        }
    }

    /// Turning the weather item off removes it and turning it on makes it again, like a helper that
    /// quits and starts again, so macOS puts it back where it was. Hiding it with isVisible instead
    /// lost its place: an item that was hidden from the start went to the right end when shown.
    private func showWeatherItem() {
        guard statusItem == nil else { return }
        statusItem = makeStatusItem(autosaveName: "AIUsageBar.weather")
    }

    private func removeWeatherItem() {
        guard let item = statusItem else { return }
        NSStatusBar.system.removeStatusItem(item)
        statusItem = nil
    }

    private func makeStatusItem(autosaveName: String) -> NSStatusItem {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.autosaveName = autosaveName
        // Earlier versions hid the weather item with isVisible, which macOS remembers per autosaveName.
        if !item.isVisible {
            item.isVisible = true
        }
        if let button = item.button {
            button.imagePosition = .imageOnly
            button.imageScaling = .scaleNone
        }
        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.delegate = self
        item.menu = menu
        return item
    }

    // MARK: Drawing

    private func render() {
        publishState()
        guard let item = statusItem else { return }
        let base = menuBarFontSize()
        switch role {
        case .main:
            renderWeather(item, base: base)
        case .codex:
            renderUsage(item, fallbackSymbol: "o.circle", name: "Codex", base: base)
        case .claude:
            renderUsage(item, fallbackSymbol: "c.circle", name: "Claude", base: base)
        }
    }

    private func renderUsage(_ item: NSStatusItem, fallbackSymbol: String, name: String, base: CGFloat) {
        var value = "—"
        var dimmed = true
        var tooltip = localized("tooltip.usageLoading", name)
        if let weekly = usageState.snapshot?.weekly {
            let percent = displayPercent(weekly)
            value = localized("format.percent", percent)
            dimmed = usageState.isStale
            tooltip = localized("tooltip.usage", name, percent)
            if let resetsAt = weekly.resetsAt, resetsAt > Date() {
                tooltip += localized("tooltip.usageResets", resetFormatter.string(from: resetsAt))
            }
        } else if let error = usageState.lastError {
            tooltip = localized("tooltip.error", name, error)
        }
        item.button?.image = Renderer.usageImage(logo: logo, fallbackSymbol: fallbackSymbol,
                                                 label: localized("menubar.weekly"),
                                                 value: value, dimmed: dimmed, base: base)
        item.button?.toolTip = tooltip
    }

    private func renderWeather(_ item: NSStatusItem, base: CGFloat) {
        var symbol = "cloud.fill"
        var text = localized("format.temperatureMissing")
        var dimmed = true
        var tooltip = localized("tooltip.weatherLoading")
        if let weather = weatherState.snapshot {
            symbol = Weather.symbolName(code: weather.code, isDay: weather.isDay)
            text = localized("format.temperature", Int(weather.temperature.rounded()))
            dimmed = Date().timeIntervalSince(weather.fetchedAt) > 90 * 60
            tooltip = localized("tooltip.weather", weather.place ?? localized("menu.currentLocation"),
                                Weather.description(code: weather.code), text)
        } else if let error = weatherState.error {
            tooltip = localized("tooltip.weatherError", error)
        }
        item.button?.image = Renderer.weatherImage(symbol: symbol, text: text, dimmed: dimmed, base: base)
        item.button?.toolTip = tooltip
    }

    // MARK: Refreshing

    private func refreshUsage() {
        guard role != .main, !usageState.isFetching else { return }
        usageState.isFetching = true
        lastUsageAttempt = Date()
        publishState()
        let completion: (Result<UsageSnapshot, Error>) -> Void = { [weak self] result in
            DispatchQueue.main.async {
                self?.finishUsageFetch(result)
            }
        }
        if role == .codex {
            codexProvider.fetch(completion)
        } else {
            claudeProvider.fetch(completion)
        }
    }

    private func finishUsageFetch(_ result: Result<UsageSnapshot, Error>) {
        usageState.isFetching = false
        switch result {
        case .success(let snapshot):
            usageState.snapshot = snapshot
            usageState.lastError = nil
            usageState.lastSuccess = Date()
            let weekly = snapshot.weekly.map { String(format: "%.1f%%", $0.usedPercent) } ?? "n/a"
            logLine("weekly used \(weekly) (\(snapshot.source))")
        case .failure(let error):
            usageState.lastError = error.localizedDescription
            logLine("error: \(error.localizedDescription)")
        }
        render()
    }

    private func refreshWeather() {
        guard role == .main, ItemSwitches.isOn(.main), !weatherState.isFetching else { return }
        weatherState.isFetching = true
        publishState()
        weatherProvider.fetch { [weak self] result in
            guard let self = self else { return }
            self.weatherState.isFetching = false
            switch result {
            case .success(let snapshot):
                self.weatherState.snapshot = snapshot
                self.weatherState.error = nil
                logLine("weather \(snapshot.temperature)°C, code \(snapshot.code) (\(snapshot.locationSource))")
            case .failure(let error):
                self.weatherState.error = error.localizedDescription
                logLine("weather error: \(error.localizedDescription)")
            }
            self.render()
        }
    }

    private func refreshNow() {
        switch role {
        case .main:
            refreshWeather()
        case .codex:
            logo = LogoLoader.load("codex")
            render()
            refreshUsage()
        case .claude:
            logo = LogoLoader.load("claude")
            render()
            refreshUsage()
        }
    }

    // MARK: Shared state

    /// Writes what this process knows, for the menus of the other two.
    private func publishState() {
        switch role {
        case .main:
            SharedState.publish(currentWeatherState(), as: .main)
        case .codex, .claude:
            SharedState.publish(usageState, as: role)
        }
    }

    private func currentWeatherState() -> WeatherState {
        var state = weatherState
        state.openAtLogin = LoginItem.isEnabled
        state.turnedOffItems = ItemSwitches.turnedOff
        return state
    }

    // MARK: Menus

    /// The same menu for all three items: weather, Codex, Claude (clicking a section's title turns
    /// that item off or on), then the sources, the time of the latest update and the actions.
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let main = role == .main ? currentWeatherState() : SharedState.read(WeatherState.self, from: .main)
        let turnedOff = main?.turnedOffItems ?? []
        let weather = turnedOff.contains(.main) ? nil : main
        let usages = [(AppRole.codex, "Codex"), (AppRole.claude, "Claude")].map { usageRole, title in
            (role: usageRole, title: title,
             state: turnedOff.contains(usageRole) ? nil
                 : usageRole == role ? usageState : SharedState.read(UsageState.self, from: usageRole))
        }
        // A section that is off shows only its title.
        addSectionTitle(menu, localized("menu.weather"), for: .main, main: main)
        if !turnedOff.contains(.main) {
            buildWeatherSection(menu, weather)
        }
        for usage in usages {
            menu.addItem(NSMenuItem.separator())
            addSectionTitle(menu, localized("menu.usage", usage.title), for: usage.role, main: main)
            if !turnedOff.contains(usage.role) {
                buildUsageSection(menu, usage.state)
            }
        }
        menu.addItem(NSMenuItem.separator())

        var sources: [String] = []
        var updates: [Date] = []
        if let snapshot = weather?.snapshot {
            sources.append("Open Meteo")
            updates.append(snapshot.fetchedAt)
        }
        for usage in usages {
            if let snapshot = usage.state?.snapshot {
                sources.append(snapshot.source)
            }
            if let lastSuccess = usage.state?.lastSuccess {
                updates.append(lastSuccess)
            }
        }
        if !sources.isEmpty {
            addInfo(menu, localized("menu.sources", sources.joined(separator: localized("format.listSeparator"))))
        }
        // Clicking the update time (or ⌘R) updates everything now.
        let updated = updates.max().map { timeFormatter.string(from: $0) } ?? "—"
        addAction(menu, title: localized("menu.updated", updated), action: #selector(refreshEverything), key: "r",
                  hoverText: localized("menu.updateNow"))
        let login = addAction(menu, title: localized("menu.openAtLogin"), action: #selector(toggleLoginItem), key: "")
        login.state = main?.openAtLogin == true ? .on : .off
        login.isEnabled = main != nil
        menu.addItem(NSMenuItem.separator())
        addAction(menu, title: localized("menu.quit"), action: #selector(quitApp), key: "q")
    }

    func menuWillOpen(_ menu: NSMenu) {
        DistributedNotificationCenter.default().postNotificationName(Signals.menuOpened, object: nil, userInfo: nil,
                                                                     deliverImmediately: true)
    }

    func menu(_ menu: NSMenu, willHighlight item: NSMenuItem?) {
        if let item = item as? HoverTipMenuItem, let text = item.hoverText {
            hoverTip.show(text, below: item)
        } else {
            hoverTip.hide()
        }
    }

    func menuDidClose(_ menu: NSMenu) {
        hoverTip.hide()
    }

    /// Some item's menu opened (this one's too): update the usage if it was last tried more than
    /// 2 minutes ago. Counting failed tries too keeps a rate-limited service (429) from being asked
    /// again every time a menu opens.
    @objc private func menuOpenedSomewhere(_ notification: Notification) {
        guard role != .main else { return }
        if Date().timeIntervalSince(lastUsageAttempt ?? .distantPast) > 120 {
            refreshUsage()
        }
    }

    private func buildUsageSection(_ menu: NSMenu, _ state: UsageState?) {
        guard let state = state else {
            addInfo(menu, localized("menu.loading"))
            return
        }
        if let snapshot = state.snapshot {
            if let weekly = snapshot.weekly {
                addWindow(menu, label: localized("menu.weekly"), weekly)
            } else {
                addInfo(menu, localized("menu.weeklyNoData"))
            }
            if let session = snapshot.session {
                addWindow(menu, label: localized("menu.session"), session)
            }
        } else if state.isFetching {
            addInfo(menu, localized("menu.fetching"))
        }
        if let error = state.lastError {
            addInfo(menu, localized("menu.error", error))
        }
    }

    private func buildWeatherSection(_ menu: NSMenu, _ state: WeatherState?) {
        guard let state = state else {
            addInfo(menu, localized("menu.loading"))
            return
        }
        if let weather = state.snapshot {
            let temperature = localized("format.temperature", Int(weather.temperature.rounded()))
            addInfo(menu, localized("menu.weatherLine", weather.place ?? localized("menu.currentLocation"),
                                    Weather.description(code: weather.code), temperature))
        } else {
            addInfo(menu, state.isFetching ? localized("menu.fetching") : localized("menu.noData"))
        }
        if let error = state.error {
            addInfo(menu, localized("menu.error", error))
        }
    }

    /// A section's bold title. Clicking it turns that item off, or on again when it is off; the hint
    /// says which (turn off or turn on). Only the main app can change it, so the title is plain text while
    /// its state is unknown.
    private func addSectionTitle(_ menu: NSMenu, _ title: String, for item: AppRole, main: WeatherState?) {
        guard let main = main else {
            addInfo(menu, title, bold: true)
            return
        }
        let isOn = !main.turnedOffItems.contains(item)
        let menuItem = addAction(menu, title: title, action: #selector(switchItemChosen(_:)), key: "",
                                 hoverText: isOn ? localized("menu.turnOff") : localized("menu.turnOn"), bold: true)
        menuItem.representedObject = ItemSwitch(item: item, on: !isOn)
    }

    /// The percentage used; when it resets appears as soon as the item is highlighted (see HoverTip).
    /// A window that has not started yet (nothing used, no reset time) says so instead.
    private func addWindow(_ menu: NSMenu, label: String, _ window: UsageWindow) {
        let percent = displayPercent(window)
        var hoverText: String?
        if let resetsAt = window.resetsAt, resetsAt > Date() {
            hoverText = localized("menu.resets", resetFormatter.string(from: resetsAt), relativeDescription(resetsAt))
        } else if percent == 0 {
            hoverText = localized("menu.notStarted")
        }
        addInfo(menu, localized("menu.percent", label, percent), hoverText: hoverText)
    }

    @discardableResult
    private func addAction(_ menu: NSMenu, title: String, action: Selector, key: String,
                           hoverText: String? = nil, bold: Bool = false) -> NSMenuItem {
        let item = HoverTipMenuItem(title: title, action: action, keyEquivalent: key)
        item.hoverText = hoverText
        if bold {
            makeBold(item)
        }
        item.target = self
        item.isEnabled = true
        menu.addItem(item)
        return item
    }

    private func addInfo(_ menu: NSMenu, _ text: String, bold: Bool = false, hoverText: String? = nil) {
        let item = HoverTipMenuItem(title: text, action: nil, keyEquivalent: "")
        item.hoverText = hoverText
        if bold {
            makeBold(item)
        }
        item.isEnabled = true
        menu.addItem(item)
    }

    private func makeBold(_ item: NSMenuItem) {
        item.attributedTitle = NSAttributedString(string: item.title, attributes: [
            .font: NSFont.boldSystemFont(ofSize: NSFont.systemFontSize),
        ])
    }

    // MARK: Actions

    @objc private func refreshEverything() {
        // Every process (this one included) listens for this and refreshes its own item.
        DistributedNotificationCenter.default().postNotificationName(Signals.refresh, object: nil, userInfo: nil,
                                                                     deliverImmediately: true)
    }

    @objc private func refreshRequested(_ notification: Notification) {
        refreshNow()
    }

    @objc private func toggleLoginItem() {
        if role == .main {
            LoginItem.toggle()
            publishState()
        } else {
            DistributedNotificationCenter.default().postNotificationName(Signals.toggleLoginItem, object: nil,
                                                                         userInfo: nil, deliverImmediately: true)
        }
    }

    @objc private func switchItemChosen(_ sender: NSMenuItem) {
        guard let choice = sender.representedObject as? ItemSwitch else { return }
        if role == .main {
            switchItem(choice.item, on: choice.on)
        } else {
            DistributedNotificationCenter.default().postNotificationName(
                Signals.switchItem, object: nil, userInfo: ["item": choice.item.rawValue, "on": choice.on],
                deliverImmediately: true)
        }
    }

    @objc private func itemSwitchRequested(_ notification: Notification) {
        guard role == .main, let name = notification.userInfo?["item"] as? String,
              let item = AppRole(rawValue: name), let on = notification.userInfo?["on"] as? Bool else { return }
        switchItem(item, on: on)
    }

    /// Main app only. Turning a helper off quits it (and it is not restarted); turning it on starts it.
    /// Turning off the last item that is on quits the whole app instead and keeps that item on, so it
    /// is there again the next time the app opens.
    private func switchItem(_ item: AppRole, on: Bool) {
        guard role == .main, ItemSwitches.isOn(item) != on else { return }
        if !on && !ItemSwitches.canTurnOff(item, turnedOff: ItemSwitches.turnedOff) {
            logLine("\(item.rawValue) item is the last one on; quitting instead of turning it off")
            quitApp()
            return
        }
        ItemSwitches.set(item, on: on)
        logLine("\(item.rawValue) item turned \(on ? "on" : "off")")
        switch item {
        case .main:
            if on {
                showWeatherItem()
                render()
                refreshWeather()
            } else {
                removeWeatherItem()
            }
        case .codex, .claude:
            guard let helper = Self.helpers.first(where: { $0.role == item }) else { break }
            if on {
                helperRestarts[helper.identifier] = nil
                startHelper(identifier: helper.identifier, file: helper.file) {}
            } else {
                for application in NSRunningApplication.runningApplications(withBundleIdentifier: helper.identifier) {
                    application.terminate()
                }
            }
        }
        publishState()
    }

    @objc private func loginItemToggleRequested(_ notification: Notification) {
        guard role == .main else { return }
        LoginItem.toggle()
        publishState()
    }

    @objc private func quitApp() {
        isQuitting = true
        DistributedNotificationCenter.default().postNotificationName(Signals.quitAll, object: nil, userInfo: nil,
                                                                     deliverImmediately: true)
        if role == .main { terminateHelpers() }
        NSApp.terminate(nil)
    }

    @objc private func quitRequested(_ notification: Notification) {
        isQuitting = true
        if role == .main { terminateHelpers() }
        NSApp.terminate(nil)
    }

    @objc private func periodicRefresh() {
        if role == .main {
            refreshWeather()
        } else {
            refreshUsage()
        }
    }

    @objc private func minuteTick() {
        render()
    }

    @objc private func systemDidWake(_ notification: Notification) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 8) { [weak self] in
            self?.refreshNow()
        }
    }
}

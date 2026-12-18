// Entry point: the menu bar app, or with --diagnose the check that build.sh runs.

import AppKit

@main
enum AIUsageBarMain {
    @MainActor
    static func main() {
        signal(SIGPIPE, SIG_IGN)
        AppLog.tag = AppRole.current.rawValue
        let arguments = CommandLine.arguments
        if arguments.contains("--diagnose") {
            Diag.enabled = true
            AppLog.tag = "diagnose"
            var previewPath: String?
            if let index = arguments.firstIndex(of: "--preview"), index + 1 < arguments.count {
                previewPath = arguments[index + 1]
            }
            Diagnostics.run(previewPath: previewPath)
            exit(0)
        }
        let application = NSApplication.shared
        let delegate = AppDelegate()
        application.delegate = delegate
        application.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) {
            application.run()
        }
    }
}

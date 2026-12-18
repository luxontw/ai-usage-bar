// Lets Claude Code refresh its own login (used by ClaudeProvider).

import Darwin
import Foundation

/// Opens Claude Code for a few seconds in a private, empty folder so that it refreshes its own login.
/// MCP servers and hooks are switched off for this short session.
enum ClaudeTerminalProbe {
    static func run(claudePath: String, environment: [String: String]) {
        var primary: Int32 = -1
        var secondary: Int32 = -1
        var size = winsize(ws_row: 40, ws_col: 120, ws_xpixel: 0, ws_ypixel: 0)
        guard openpty(&primary, &secondary, nil, nil, &size) == 0 else {
            logLine("openpty failed")
            return
        }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: claudePath)
        process.arguments = ["--strict-mcp-config", "--mcp-config", "{\"mcpServers\":{}}",
                             "--settings", "{\"disableAllHooks\":true}"]
        var probeEnvironment = environment
        probeEnvironment["TERM"] = "xterm-256color"
        probeEnvironment["CLAUDE_CODE_DISABLE_ALTERNATE_SCREEN"] = "1"
        process.environment = probeEnvironment
        process.currentDirectoryURL = Paths.probeDir

        let secondaryHandle = FileHandle(fileDescriptor: secondary, closeOnDealloc: true)
        process.standardInput = secondaryHandle
        process.standardOutput = secondaryHandle
        process.standardError = secondaryHandle
        let primaryHandle = FileHandle(fileDescriptor: primary, closeOnDealloc: true)
        let screen = LockedData(limit: 400_000)
        primaryHandle.readabilityHandler = { handle in
            let chunk = handle.availableData
            if chunk.isEmpty { handle.readabilityHandler = nil } else { screen.append(chunk) }
        }
        do {
            try process.run()
        } catch {
            primaryHandle.readabilityHandler = nil
            logLine("could not start Claude Code: \(error.localizedDescription)")
            return
        }

        func send(_ text: String) {
            let bytes = Array(text.utf8)
            bytes.withUnsafeBufferPointer { buffer in
                _ = Darwin.write(primary, buffer.baseAddress, buffer.count)
            }
        }

        let start = Date()
        var answeredTrust = false
        var sentStatus = false
        while process.isRunning && Date().timeIntervalSince(start) < 14 {
            Thread.sleep(forTimeInterval: 0.5)
            let elapsed = Date().timeIntervalSince(start)
            let recent = String(decoding: screen.tail(8_000), as: UTF8.self).lowercased()
            if !answeredTrust && recent.contains("trust") {
                // Workspace-trust question for the empty probe folder: accept the highlighted "Yes".
                send("\r")
                answeredTrust = true
                continue
            }
            if !sentStatus && elapsed > 4 {
                send("/status\r")
                sentStatus = true
            }
            if sentStatus && elapsed > 10 { break }
        }
        if !process.isRunning && !sentStatus {
            let output = String(decoding: screen.tail(400), as: UTF8.self)
                .replacingOccurrences(of: "\u{1b}\\[[0-9;?]*[A-Za-z]", with: "", options: .regularExpression)
            logLine("Claude Code exited early: \(output.prefix(200))")
        }
        send("\u{1b}")
        Thread.sleep(forTimeInterval: 0.4)
        send("/exit\r")
        Thread.sleep(forTimeInterval: 1.2)
        if process.isRunning {
            process.terminate()
            Thread.sleep(forTimeInterval: 0.6)
            if process.isRunning { kill(process.processIdentifier, SIGKILL) }
        }
        primaryHandle.readabilityHandler = nil
        logLine("Claude Code probe finished (trust answered: \(answeredTrust), status sent: \(sentStatus))")
    }
}

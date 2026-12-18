// Finding the Codex and Claude logos.

import AppKit

/// The app does not draw any company logo itself. It uses, in this order:
///   1. image files in icons/ of the source folder or of ~/Library/Application Support/AIUsageBar
///      (codex.png / claude.png, or .pdf / .svg)
///   2. entries in icons.json in either of those folders (an image file, or a named image inside another app)
///   3. a menu bar icon that ships inside an app installed on this Mac (Claude.app, ChatGPT.app, Codex.app)
///   4. otherwise a plain placeholder symbol
enum LogoLoader {
    static func load(_ provider: String) -> NSImage? {
        let image = userImage(provider) ?? configuredImage(provider) ?? automaticImage(provider)
        return image.map { trimmed($0) }
    }

    private static var iconFolders: [URL] {
        [Paths.sourceDir.appendingPathComponent("icons", isDirectory: true),
         Paths.supportDir.appendingPathComponent("icons", isDirectory: true)]
    }

    private static func userImage(_ provider: String) -> NSImage? {
        for folder in iconFolders {
            for fileExtension in ["pdf", "png", "svg", "tiff", "jpg"] {
                let url = folder.appendingPathComponent("\(provider).\(fileExtension)")
                guard FileManager.default.fileExists(atPath: url.path) else { continue }
                if let image = NSImage(contentsOf: url) {
                    logLine("logo \(provider): \(url.path)")
                    return image
                }
                logLine("logo \(provider): could not read \(url.path)")
            }
        }
        return nil
    }

    private static func configuredImage(_ provider: String) -> NSImage? {
        for folder in [Paths.sourceDir, Paths.supportDir] {
            let url = folder.appendingPathComponent("icons.json")
            guard let data = try? Data(contentsOf: url),
                  let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
                  let entries = object[provider] as? [[String: Any]] else { continue }
            for entry in entries {
                if let file = entry["file"] as? String {
                    let path = (file as NSString).expandingTildeInPath
                    if let image = NSImage(contentsOfFile: path) {
                        logLine("logo \(provider): \(path)")
                        return image
                    }
                }
                if let bundlePath = entry["bundle"] as? String, let name = entry["name"] as? String,
                   let bundle = Bundle(path: bundlePath), let image = bundle.image(forResource: name) {
                    logLine("logo \(provider): \(name) in \(bundlePath)")
                    return image
                }
            }
        }
        return nil
    }

    private static func automaticImage(_ provider: String) -> NSImage? {
        switch provider {
        case "claude":
            return bestMenuBarIcon(in: ["/Applications/Claude.app/Contents/Resources"])
        case "codex":
            if let image = bestMenuBarIcon(in: ["/Applications/Codex.app/Contents/Resources",
                                                "/Applications/ChatGPT.app/Contents/Resources"],
                                           preferredWords: ["codex", "chatgpt", "openai"]) {
                return image
            }
            if let bundle = Bundle(path: "/Applications/ChatGPT.app"),
               let image = bundle.image(forResource: "Icon_Assets/Blossom") {
                logLine("logo (automatic): Icon_Assets/Blossom in ChatGPT.app")
                return image
            }
            return nil
        default:
            return nil
        }
    }

    private static func bestMenuBarIcon(in folders: [String], preferredWords: [String] = []) -> NSImage? {
        var candidates: [(path: String, score: Int)] = []
        for folder in folders {
            guard let enumerator = FileManager.default.enumerator(atPath: folder) else { continue }
            while let relative = enumerator.nextObject() as? String {
                if enumerator.level > 3 {
                    enumerator.skipDescendants()
                    continue
                }
                let name = (relative.lowercased() as NSString).lastPathComponent
                guard name.hasSuffix(".png") || name.hasSuffix(".pdf") else { continue }
                // macOS menu bar icons are "...Template" images (e.g. TrayIconTemplate.png, chatgptTemplate.png).
                let looksLikeMenuIcon = name.contains("template") || name.contains("tray") || name.contains("menubar")
                    || name.contains("menu-bar") || name.contains("statusbar") || name.contains("status-bar")
                    || name.contains("statusitem")
                guard looksLikeMenuIcon else { continue }
                var score = 0
                if name.contains("template") { score += 10 }
                for word in preferredWords where name.contains(word) { score += 5 }
                if name.contains("@3x") { score += 3 } else if name.contains("@2x") { score += 2 }
                if name.hasSuffix(".pdf") { score += 4 }
                for word in ["badge", "notification", "unread", "active", "update", "alert", "dot"] where name.contains(word) {
                    score -= 20
                }
                candidates.append((path: folder + "/" + relative, score: score))
            }
        }
        for candidate in candidates.sorted(by: { $0.score > $1.score }) {
            if let image = NSImage(contentsOfFile: candidate.path) {
                logLine("logo (automatic): \(candidate.path)")
                return image
            }
        }
        return nil
    }

    /// Crops transparent padding so every logo fills the same square.
    static func trimmed(_ image: NSImage) -> NSImage {
        let size = image.size
        guard size.width > 0, size.height > 0 else { return image }
        let scale = 256 / max(size.width, size.height)
        let pixelWidth = max(1, Int((size.width * scale).rounded()))
        let pixelHeight = max(1, Int((size.height * scale).rounded()))
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixelWidth, pixelsHigh: pixelHeight,
                                         bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                         colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return image }
        rep.size = NSSize(width: pixelWidth, height: pixelHeight)
        guard let context = NSGraphicsContext(bitmapImageRep: rep) else { return image }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        image.draw(in: NSRect(x: 0, y: 0, width: pixelWidth, height: pixelHeight))
        NSGraphicsContext.restoreGraphicsState()
        guard let pixels = rep.bitmapData else { return image }

        var minColumn = pixelWidth, maxColumn = -1, minRow = pixelHeight, maxRow = -1
        let bytesPerRow = rep.bytesPerRow
        let samples = rep.samplesPerPixel
        for row in 0..<pixelHeight {
            for column in 0..<pixelWidth where pixels[row * bytesPerRow + column * samples + 3] > 20 {
                minColumn = min(minColumn, column)
                maxColumn = max(maxColumn, column)
                minRow = min(minRow, row)
                maxRow = max(maxRow, row)
            }
        }
        guard maxColumn >= minColumn, maxRow >= minRow else { return image }
        // Bitmap rows run top-down; image coordinates run bottom-up.
        let source = NSRect(x: CGFloat(minColumn) / scale,
                            y: CGFloat(pixelHeight - 1 - maxRow) / scale,
                            width: CGFloat(maxColumn - minColumn + 1) / scale,
                            height: CGFloat(maxRow - minRow + 1) / scale)
        let result = NSImage(size: source.size, flipped: false) { rect in
            image.draw(in: rect, from: source, operation: .sourceOver, fraction: 1)
            return true
        }
        result.isTemplate = true
        return result
    }
}

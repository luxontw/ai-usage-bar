// Makes Resources/AppIcon/AppIcon.icns: the white gauge from Resources/AppIcon/gauge.svg
// (Lucide, ISC license) on a black macOS app icon shape.
// usage: xcrun swift scripts/make-icon.swift   (only needed after changing the icon; the .icns is in git)

import AppKit
import SwiftUI

let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
let folder = root.appendingPathComponent("Resources/AppIcon", isDirectory: true)

// The glyph, drawn in white.
let svgText = try String(contentsOf: folder.appendingPathComponent("gauge.svg"), encoding: .utf8)
    .replacingOccurrences(of: "currentColor", with: "#FFFFFF")
guard let glyph = NSImage(data: Data(svgText.utf8)) else {
    fatalError("could not read gauge.svg")
}

// Apple's macOS icon grid on a 1024 canvas: an 824 × 824 shape with continuous corners, 100 from each edge.
let shapeInset: CGFloat = 100 / 1024
let cornerRadius: CGFloat = 185.4 / 1024
// The gauge's 24 × 24 view box, as a share of the canvas.
let glyphSize: CGFloat = 540 / 1024
// The gauge is open at the bottom and turns around a point below its middle, so even centered by
// its visible bounds it looks low. Move it up by this share of the canvas.
let opticalLift: CGFloat = 24 / 1024

/// The part of the glyph that is not transparent, as a share of its view box (origin at the bottom left).
/// The gauge does not fill its view box evenly, so it is centered by this box, not by the view box.
func visibleBounds(of image: NSImage) -> CGRect {
    let pixels = 1024
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    image.draw(in: NSRect(x: 0, y: 0, width: pixels, height: pixels))
    NSGraphicsContext.restoreGraphicsState()
    let data = rep.bitmapData!
    var minX = pixels, maxX = -1, minRow = pixels, maxRow = -1
    for row in 0..<pixels {
        for x in 0..<pixels where data[row * rep.bytesPerRow + x * 4 + 3] > 0 {
            minX = min(minX, x); maxX = max(maxX, x); minRow = min(minRow, row); maxRow = max(maxRow, row)
        }
    }
    // Bitmap rows run top-down.
    let side = CGFloat(pixels)
    return CGRect(x: CGFloat(minX) / side, y: CGFloat(pixels - 1 - maxRow) / side,
                  width: CGFloat(maxX - minX + 1) / side, height: CGFloat(maxRow - minRow + 1) / side)
}
let visible = visibleBounds(of: glyph)

func render(_ pixels: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    let size = CGFloat(pixels)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let context = NSGraphicsContext.current!.cgContext
    context.clear(CGRect(x: 0, y: 0, width: size, height: size))

    let shape = CGRect(x: 0, y: 0, width: size, height: size).insetBy(dx: size * shapeInset, dy: size * shapeInset)
    let path = RoundedRectangle(cornerRadius: size * cornerRadius, style: .continuous).path(in: shape).cgPath
    context.addPath(path)
    context.setFillColor(NSColor.black.cgColor)
    context.fillPath()

    let side = size * glyphSize
    // Put the middle of the visible glyph in the middle of the shape, then lift it a little.
    let glyphRect = CGRect(x: size / 2 - visible.midX * side, y: size / 2 - visible.midY * side + size * opticalLift,
                           width: side, height: side)
    glyph.draw(in: glyphRect, from: .zero, operation: .sourceOver, fraction: 1)

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let iconset = FileManager.default.temporaryDirectory.appendingPathComponent("AppIcon-\(UUID().uuidString).iconset")
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: iconset) }
for points in [16, 32, 128, 256, 512] {
    try render(points).write(to: iconset.appendingPathComponent("icon_\(points)x\(points).png"))
    try render(points * 2).write(to: iconset.appendingPathComponent("icon_\(points)x\(points)@2x.png"))
}
try render(1024).write(to: folder.appendingPathComponent("AppIcon.png"))

let iconutil = Process()
iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
iconutil.arguments = ["-c", "icns", iconset.path, "-o", folder.appendingPathComponent("AppIcon.icns").path]
try iconutil.run()
iconutil.waitUntilExit()
guard iconutil.terminationStatus == 0 else { fatalError("iconutil failed") }
print("wrote \(folder.path)/AppIcon.icns and AppIcon.png")

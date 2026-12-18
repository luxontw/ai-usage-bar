// Drawing the menu bar items.

import AppKit
import CoreText

/// Draws the menu bar items as template images, so macOS tints them white on a dark
/// menu bar and black on a light one. All sizes are relative to the menu bar font size
/// and were measured from the reference screenshot.
enum Renderer {
    static let itemHeight: CGFloat = 22
    /// Visible space between an item's icon and its text, the same in all three items.
    static let iconTextGap: CGFloat = 0.40
    /// Empty space on each side of an item's visible content. macOS adds its own spacing between items.
    static let edgePadding: CGFloat = 1
    /// What macOS leaves between two status item images (measured on macOS 27); used by the preview.
    static let itemSpacing: CGFloat = 16

    static func usageImage(logo: NSImage?, fallbackSymbol: String, label: String, value: String,
                           dimmed: Bool, base: CGFloat) -> NSImage {
        let height = itemHeight
        let logoSide = base * 1.07
        let labelFont = NSFont.systemFont(ofSize: base * 0.67, weight: .regular)
        let valueFont = NSFont.systemFont(ofSize: base * 0.85, weight: .bold)
        let labelLine = makeLine(label, font: labelFont)
        let valueLine = makeLine(value, font: valueFont)
        let baselineGap = base * 0.835
        let blockHeight = baselineGap + labelFont.capHeight
        let valueBaseline = halfPoint((height - blockHeight) / 2) - 0.5
        let labelBaseline = valueBaseline + halfPoint(baselineGap)
        let logoImage = logo ?? symbolImage(fallbackSymbol, pointSize: logoSide * 0.9).map { LogoLoader.trimmed($0) }
        // The logo fits in a logoSide square; a narrow logo takes only its own width.
        let logoSize = logoImage.map { aspectFit($0.size, in: NSRect(x: 0, y: 0, width: logoSide, height: logoSide)).size }
            ?? NSSize(width: logoSide, height: logoSide)
        // Lay out by the ink of the text, not its advance, so every item has the same visible gaps.
        let labelInk = inkBounds(labelLine)
        let valueInk = inkBounds(valueLine)
        let textInk = labelInk.union(valueInk)
        let layout = horizontalLayout(iconWidth: logoSize.width, textInkWidth: textInk.width, base: base)
        let textX = layout.textX - textInk.minX
        let width = layout.width
        let logoRect = NSRect(x: layout.iconX, y: (height - logoSize.height) / 2, width: logoSize.width, height: logoSize.height)

        let image = NSImage(size: NSSize(width: width, height: height), flipped: false) { _ in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            context.saveGState()
            if dimmed { context.setAlpha(0.42) }
            context.beginTransparencyLayer(auxiliaryInfo: nil)
            logoImage?.draw(in: logoRect, from: .zero, operation: .sourceOver, fraction: 1)
            Renderer.drawLine(labelLine, x: textX, baseline: labelBaseline, context: context)
            Renderer.drawLine(valueLine, x: textX, baseline: valueBaseline, context: context)
            context.endTransparencyLayer()
            context.restoreGState()
            return true
        }
        image.isTemplate = true
        return image
    }

    static func weatherImage(symbol: String, text: String, dimmed: Bool, base: CGFloat) -> NSImage {
        let height = itemHeight
        let font = NSFont.systemFont(ofSize: base, weight: .regular)
        let line = makeLine(text, font: font)
        let icon = weatherGlyph(symbol, base: base)
        let iconSize = icon?.size ?? NSSize(width: base, height: base)
        let textInk = inkBounds(line)
        let layout = horizontalLayout(iconWidth: iconSize.width, textInkWidth: textInk.width, base: base)
        let textX = layout.textX - textInk.minX
        let width = layout.width
        let baseline = halfPoint((height - font.capHeight) / 2) + 0.5
        let iconRect = NSRect(x: layout.iconX, y: (height - iconSize.height) / 2 - 0.5,
                              width: iconSize.width, height: iconSize.height)

        let image = NSImage(size: NSSize(width: width, height: height), flipped: false) { _ in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            context.saveGState()
            if dimmed { context.setAlpha(0.42) }
            context.beginTransparencyLayer(auxiliaryInfo: nil)
            icon?.draw(in: iconRect)
            Renderer.drawLine(line, x: textX, baseline: baseline, context: context)
            context.endTransparencyLayer()
            context.restoreGState()
            return true
        }
        image.isTemplate = true
        return image
    }

    /// Weather symbol cropped to its visible glyph and scaled so that the cloud is
    /// 0.757 × the font size tall, as in the screenshot; other symbols use the same scale.
    static func weatherGlyph(_ name: String, base: CGFloat) -> NSImage? {
        guard let raw = symbolImage(name, pointSize: 100) ?? symbolImage("cloud.fill", pointSize: 100) else { return nil }
        let glyph = LogoLoader.trimmed(raw)
        var scale = base / 100
        if let cloudRaw = symbolImage("cloud.fill", pointSize: 100) {
            let cloud = LogoLoader.trimmed(cloudRaw)
            if cloud.size.height > 0 { scale = (0.757 * base) / cloud.size.height }
        }
        let size = NSSize(width: glyph.size.width * scale, height: glyph.size.height * scale)
        let result = NSImage(size: size, flipped: false) { rect in
            glyph.draw(in: rect)
            return true
        }
        result.isTemplate = true
        return result
    }

    static func symbolImage(_ name: String, pointSize: CGFloat) -> NSImage? {
        guard let image = NSImage(systemSymbolName: name, accessibilityDescription: nil) else { return nil }
        return image.withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: pointSize, weight: .regular))
    }

    static func makeLine(_ text: String, font: NSFont) -> CTLine {
        let attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): NSColor.black.cgColor,
        ]
        let attributed = NSAttributedString(string: text, attributes: attributes)
        return CTLineCreateWithAttributedString(attributed as CFAttributedString)
    }

    /// The part of a line that ink covers, relative to its origin.
    static func inkBounds(_ line: CTLine) -> CGRect {
        let bounds = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
        return bounds.isNull || bounds.isEmpty ? .zero : bounds
    }

    /// Where the icon and the text ink start, and the image width: edgePadding, icon, iconTextGap, text, edgePadding.
    /// The image is a whole number of points wide; the rounding is split between both sides, so the
    /// visible space between items stays the same whatever the numbers are.
    static func horizontalLayout(iconWidth: CGFloat, textInkWidth: CGFloat, base: CGFloat)
        -> (iconX: CGFloat, textX: CGFloat, width: CGFloat) {
        let content = iconWidth + base * iconTextGap + textInkWidth
        let width = ceil(content + edgePadding * 2)
        // On the pixel grid of a Retina screen, so the icon stays sharp.
        let iconX = halfPoint((width - content) / 2)
        return (iconX, iconX + iconWidth + base * iconTextGap, width)
    }

    static func drawLine(_ line: CTLine, x: CGFloat, baseline: CGFloat, context: CGContext) {
        context.saveGState()
        context.textMatrix = .identity
        context.textPosition = CGPoint(x: x, y: baseline)
        CTLineDraw(line, context)
        context.restoreGState()
    }

    static func halfPoint(_ value: CGFloat) -> CGFloat {
        (value * 2).rounded() / 2
    }

    static func aspectFit(_ size: NSSize, in rect: NSRect) -> NSRect {
        guard size.width > 0, size.height > 0 else { return rect }
        let scale = min(rect.width / size.width, rect.height / size.height)
        let width = size.width * scale
        let height = size.height * scale
        return NSRect(x: rect.minX + (rect.width - width) / 2, y: rect.minY + (rect.height - height) / 2,
                      width: width, height: height)
    }

    // MARK: Preview PNG (used by --diagnose: the three items as they look in the menu bar)

    static func tinted(_ image: NSImage, color: NSColor) -> NSImage {
        let fill = color.cgColor
        return NSImage(size: image.size, flipped: false) { rect in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            // The layer keeps the tint on the glyphs only, not on whatever is already behind them.
            context.beginTransparencyLayer(in: rect, auxiliaryInfo: nil)
            image.draw(in: rect)
            context.setBlendMode(.sourceAtop)
            context.setFillColor(fill)
            context.fill(rect)
            context.endTransparencyLayer()
            return true
        }
    }

    static func writePreview(items: [NSImage], to url: URL, base: CGFloat) {
        guard !items.isEmpty else { return }
        let pixelsPerPoint: CGFloat = 38.3 / base
        let barHeight = base * 2.43
        let leading = base * 0.81
        let trailing = base * 0.6
        // The same spacing as in the real menu bar.
        var totalWidth = leading + trailing
        for (index, item) in items.enumerated() {
            totalWidth += item.size.width
            if index < items.count - 1 { totalWidth += itemSpacing }
        }
        let pixelWidth = Int((totalWidth * pixelsPerPoint).rounded())
        let pixelHeight = Int((barHeight * pixelsPerPoint).rounded())
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixelWidth, pixelsHigh: pixelHeight,
                                         bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                         colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return }
        rep.size = NSSize(width: totalWidth, height: barHeight)
        guard let context = NSGraphicsContext(bitmapImageRep: rep) else { return }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        NSColor(srgbRed: 38 / 255, green: 99 / 255, blue: 150 / 255, alpha: 1).setFill()
        NSBezierPath(rect: NSRect(x: 0, y: 0, width: totalWidth, height: barHeight)).fill()
        var x = leading
        for (index, item) in items.enumerated() {
            let white = tinted(item, color: .white)
            white.draw(in: NSRect(x: x, y: (barHeight - item.size.height) / 2, width: item.size.width, height: item.size.height))
            x += item.size.width
            if index < items.count - 1 { x += itemSpacing }
        }
        NSGraphicsContext.restoreGraphicsState()
        if let data = rep.representation(using: .png, properties: [:]) {
            try? data.write(to: url)
        }
    }
}

/// Size of the menu bar font (13 pt by default); every size in Renderer is relative to it.
func menuBarFontSize() -> CGFloat {
    let font: NSFont? = NSFont.menuBarFont(ofSize: 0)
    return font?.pointSize ?? 13
}

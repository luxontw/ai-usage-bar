// A tooltip for menu items that appears as soon as the item is highlighted.

import AppKit

/// A menu item that shows `hoverText` in a HoverTip while it is highlighted.
final class HoverTipMenuItem: NSMenuItem {
    var hoverText: String?
}

/// macOS shows a menu item's toolTip only after the pointer has rested on it for 1.5 seconds,
/// and that delay can't be changed for menus. This small panel is shown right away instead:
/// call show(_:) from menu(_:willHighlight:) and hide() when the highlight moves or the menu closes.
@MainActor
final class HoverTip {
    private var panel: NSPanel?
    private let label = NSTextField(labelWithString: "")
    private let margin = NSSize(width: 7, height: 4)

    func show(_ text: String) {
        let panel = self.panel ?? makePanel()
        self.panel = panel
        label.stringValue = text
        let textSize = label.fittingSize
        let size = NSSize(width: ceil(textSize.width) + margin.width * 2, height: ceil(textSize.height) + margin.height * 2)
        label.frame = NSRect(x: margin.width, y: margin.height, width: ceil(textSize.width), height: ceil(textSize.height))
        panel.setFrame(NSRect(origin: origin(for: size), size: size), display: true)
        panel.invalidateShadow()
        panel.orderFrontRegardless()
    }

    func hide() {
        panel?.orderOut(nil)
    }

    /// Below the pointer like a system tooltip; above it when there is no room below.
    private func origin(for size: NSSize) -> NSPoint {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main
        let visible = screen?.visibleFrame ?? NSRect(x: mouse.x - 2000, y: mouse.y - 2000, width: 4000, height: 4000)
        var origin = NSPoint(x: mouse.x, y: mouse.y - 24 - size.height)
        if origin.y < visible.minY {
            origin.y = mouse.y + 8
        }
        origin.x = min(max(origin.x, visible.minX), visible.maxX - size.width)
        return origin
    }

    private func makePanel() -> NSPanel {
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: true)
        // Above the open menu (set after isFloatingPanel, which would reset it).
        panel.isFloatingPanel = true
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.popUpMenu.rawValue + 1)
        panel.hidesOnDeactivate = false
        panel.ignoresMouseEvents = true
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.animationBehavior = .none
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]

        let background = NSVisualEffectView()
        background.material = .toolTip
        background.blendingMode = .behindWindow
        background.state = .active
        background.wantsLayer = true
        background.layer?.cornerRadius = 5
        background.layer?.masksToBounds = true
        panel.contentView = background

        label.font = NSFont.toolTipsFont(ofSize: 0)
        label.textColor = .labelColor
        background.addSubview(label)
        return panel
    }
}

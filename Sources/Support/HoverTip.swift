// A tooltip for menu items that appears as soon as the item is highlighted.

import AppKit

/// A menu item that shows `hoverText` in a HoverTip while it is highlighted.
final class HoverTipMenuItem: NSMenuItem {
    var hoverText: String?
}

/// macOS shows a menu item's toolTip only after the pointer has rested on it for 1.5 seconds,
/// and that delay can't be changed for menus. This small panel is shown right away instead, right
/// under the item: call show(_:below:) from menu(_:willHighlight:) and hide() when the highlight
/// moves or the menu closes.
@MainActor
final class HoverTip {
    private var panel: NSPanel?
    private let label = NSTextField(labelWithString: "")
    private let margin = NSSize(width: 7, height: 4)

    func show(_ text: String, below item: NSMenuItem) {
        let panel = self.panel ?? makePanel()
        self.panel = panel
        label.stringValue = text
        let textSize = label.fittingSize
        let size = NSSize(width: ceil(textSize.width) + margin.width * 2, height: ceil(textSize.height) + margin.height * 2)
        label.frame = NSRect(x: margin.width, y: margin.height, width: ceil(textSize.width), height: ceil(textSize.height))
        panel.setFrame(NSRect(origin: origin(for: size, below: item), size: size), display: true)
        panel.invalidateShadow()
        panel.orderFrontRegardless()
    }

    func hide() {
        panel?.orderOut(nil)
    }

    /// Right under the item's row, lined up with its text (above the row when there is no room
    /// below). If the row can't be found, under the pointer like a system tooltip.
    private func origin(for size: NSSize, below item: NSMenuItem) -> NSPoint {
        let mouse = NSEvent.mouseLocation
        let row = rowFrames(of: item)
        let anchor = row?.row ?? NSRect(x: mouse.x, y: mouse.y - 22, width: 0, height: 22)
        let screen = NSScreen.screens.first { $0.frame.intersects(anchor) } ?? NSScreen.main
        let visible = screen?.visibleFrame ?? anchor.insetBy(dx: -2000, dy: -2000)
        var origin = NSPoint(x: (row?.text.minX ?? anchor.minX) - margin.width, y: anchor.minY - size.height)
        if origin.y < visible.minY {
            origin.y = anchor.maxY
        }
        origin.x = min(max(origin.x, visible.minX), visible.maxX - size.width)
        return origin
    }

    /// The item's row in the open menu and its text, in screen coordinates. An open menu is a
    /// table with one row per item, separators included; nil if that ever changes.
    private func rowFrames(of item: NSMenuItem) -> (row: NSRect, text: NSRect)? {
        guard let menu = item.menu else { return nil }
        let index = menu.index(of: item)
        guard index >= 0 else { return nil }
        for window in NSApp.windows where window.isVisible && window.level == .popUpMenu {
            guard let root = window.contentView?.superview ?? window.contentView,
                  let table = Self.firstSubview(of: NSTableView.self, in: root),
                  index < table.numberOfRows else { continue }
            let rowRect = table.rect(ofRow: index)
            let row = window.convertToScreen(table.convert(rowRect, to: nil))
            var text = row.insetBy(dx: 14, dy: 0)
            if let rowView = table.rowView(atRow: index, makeIfNecessary: false),
               let field = Self.firstSubview(of: NSTextField.self, in: rowView) {
                text = window.convertToScreen(field.convert(field.bounds, to: nil))
            }
            return (row, text)
        }
        return nil
    }

    private static func firstSubview<View: NSView>(of type: View.Type, in view: NSView) -> View? {
        for subview in view.subviews {
            if let match = subview as? View ?? firstSubview(of: type, in: subview) {
                return match
            }
        }
        return nil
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

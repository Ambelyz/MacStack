import AppKit
import os

private let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "DockStack", category: "placement")

enum DockPosition {
    case bottom, left, right

    /// Pure: nil when no edge inset is visible (Dock auto-hidden). The menu bar (top) is ignored.
    static func from(frame: CGRect, visible: CGRect) -> DockPosition? {
        if visible.minX - frame.minX > 0.5 { return .left }
        if frame.maxX - visible.maxX > 0.5 { return .right }
        if visible.minY - frame.minY > 0.5 { return .bottom }
        return nil
    }

    static func detect(on screen: NSScreen) -> DockPosition {
        if let p = from(frame: screen.frame, visible: screen.visibleFrame) { return p }
        let o = UserDefaults(suiteName: "com.apple.dock")?.string(forKey: "orientation")
        log.notice("Dock auto-hidden; orientation default = \(o ?? "nil", privacy: .public)")
        switch o {
        case "left": return .left
        case "right": return .right
        default: return .bottom
        }
    }
}

enum PanelPlacement {
    private static let gap: CGFloat = 8
    /// The Dock's own hover label ("IA") sits just above its tile; the card starts above it instead of covering it.
    private static let labelClearance: CGFloat = 36

    static func frame(size: CGSize, icon: CGRect?, position: DockPosition, screen: NSScreen) -> NSRect {
        frame(size: size, icon: icon, position: position, visible: screen.visibleFrame)
    }

    static func frame(size: CGSize, icon: CGRect?, position: DockPosition, visible: CGRect) -> NSRect {
        let origin: CGPoint
        if let icon {
            switch position {
            case .bottom: origin = CGPoint(x: icon.midX - size.width / 2, y: icon.maxY + gap + labelClearance)
            case .left: origin = CGPoint(x: icon.maxX + gap, y: icon.midY - size.height / 2)
            case .right: origin = CGPoint(x: icon.minX - gap - size.width, y: icon.midY - size.height / 2)
            }
        } else {
            switch position {
            case .bottom: origin = CGPoint(x: visible.midX - size.width / 2, y: visible.minY + gap)
            case .left: origin = CGPoint(x: visible.minX + gap, y: visible.midY - size.height / 2)
            case .right: origin = CGPoint(x: visible.maxX - gap - size.width, y: visible.midY - size.height / 2)
            }
        }
        return clamp(CGRect(origin: origin, size: size), to: visible)
    }

    /// Without AX: along the Dock axis follow the cursor (it just clicked our Dock icon); across it, sit 8pt
    /// beyond the Dock edge, which is estimated so an auto-hidden Dock (sliding in under the cursor) still works.
    static func frame(size: CGSize, along: CGPoint, position: DockPosition, dockThickness: CGFloat,
                      screenFrame: CGRect, visible: CGRect) -> NSRect {
        let origin: CGPoint
        switch position {
        case .bottom: origin = CGPoint(x: along.x - size.width / 2, y: screenFrame.minY + dockThickness + gap + labelClearance)
        case .left: origin = CGPoint(x: screenFrame.minX + dockThickness + gap, y: along.y - size.height / 2)
        case .right: origin = CGPoint(x: screenFrame.maxX - dockThickness - gap - size.width, y: along.y - size.height / 2)
        }
        return clamp(CGRect(origin: origin, size: size), to: visible)
    }

    private static func clamp(_ r: CGRect, to visible: CGRect) -> CGRect {
        let v = visible.insetBy(dx: gap, dy: gap)
        let x = max(v.minX, min(r.minX, v.maxX - r.width))
        let y = max(v.minY, min(r.minY, v.maxY - r.height))
        return CGRect(x: x, y: y, width: r.width, height: r.height)
    }
}

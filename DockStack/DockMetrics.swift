import CoreGraphics
import Foundation
import os

private let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "DockStack", category: "dock")

/// The Dock preferences we read (never write).
struct DockPrefs: Equatable {
    var tileSize: CGFloat?
    var autohide = false
    var autohideDelay: Double?
    var timeModifier: Double?

    static func read(from defaults: UserDefaults? = UserDefaults(suiteName: "com.apple.dock")) -> DockPrefs {
        guard let defaults else { log.error("Dock preferences domain unavailable"); return DockPrefs() }
        var prefs = DockPrefs(autohide: defaults.bool(forKey: "autohide"))
        if let raw = defaults.object(forKey: "tilesize") {
            if let v = raw as? Double, v.isFinite, v > 0 { prefs.tileSize = CGFloat(v) }
            else { log.error("Dock tilesize has an unexpected type or value") }
        }
        prefs.autohideDelay = defaults.object(forKey: "autohide-delay") as? Double
        prefs.timeModifier = defaults.object(forKey: "autohide-time-modifier") as? Double
        return prefs
    }
}

/// Pure Dock geometry, so the panel can sit right above the Dock without Accessibility.
enum DockMetrics {
    static let fallbackTileSize: CGFloat = 70
    // Measured: visibleFrame inset = tilesize + 26 (bottom) or + 12 (side).
    static let bottomExtra: CGFloat = 26
    static let sideExtra: CGFloat = 12
    static let minHideDelay: TimeInterval = 0.1
    private static let slideTime: TimeInterval = 0.8

    /// The real visibleFrame inset on the Dock edge (0 when the Dock is auto-hidden).
    static func inset(position: DockPosition, frame: CGRect, visible: CGRect) -> CGFloat {
        switch position {
        case .bottom: visible.minY - frame.minY
        case .left: visible.minX - frame.minX
        case .right: frame.maxX - visible.maxX
        }
    }

    static func thickness(position: DockPosition, inset: CGFloat, tileSize: CGFloat?) -> CGFloat {
        if inset > 0.5 { return inset }
        let tile = tileSize ?? fallbackTileSize
        return tile + (position == .bottom ? bottomExtra : sideExtra)
    }

    /// The screen-edge band the Dock occupies (or slides into) on the anchor screen.
    static func strip(position: DockPosition, screenFrame f: CGRect, thickness t: CGFloat) -> CGRect {
        switch position {
        case .bottom: CGRect(x: f.minX, y: f.minY, width: f.width, height: t)
        case .left: CGRect(x: f.minX, y: f.minY, width: t, height: f.height)
        case .right: CGRect(x: f.maxX - t, y: f.minY, width: t, height: f.height)
        }
    }

    static func hideDelay(autohideDelay: Double?, timeModifier: Double?) -> TimeInterval {
        max(minHideDelay, max(autohideDelay ?? 0, 0) + slideTime * max(timeModifier ?? 1, 0))
    }

    /// Panel stays while the cursor is on it (with tolerance) or in the Dock band.
    static func isAlive(mouse: CGPoint, content: CGRect, strip: CGRect, tolerance: CGFloat = 8) -> Bool {
        content.insetBy(dx: -tolerance, dy: -tolerance).contains(mouse) || strip.contains(mouse)
    }
}

import CoreGraphics

/// Pure decision logic for closing the panel when an auto-hiding Dock slides away.
struct DockHideTracker {
    private(set) var seenVisible = false
    private var hiddenTicks = 0
    private static let ticksToClose = 2

    /// Mostly (>= half) inside some screen. A hidden Dock's tile sits off-screen (y=-95, x=-1139...).
    static func isVisible(_ tile: CGRect, screens: [CGRect]) -> Bool {
        let area = tile.width * tile.height
        guard area > 0 else { return false }
        return screens.contains { s in
            let i = s.intersection(tile)
            return !i.isNull && i.width * i.height >= area * 0.5
        }
    }

    /// Returns true when the panel should close. Debounced, and never before the tile was seen visible,
    /// so a panel opened while the Dock is already hidden follows the normal dismiss rules.
    mutating func tick(tileVisible: Bool, mouseOverPanel: Bool) -> Bool {
        if tileVisible { seenVisible = true; hiddenTicks = 0; return false }
        guard seenVisible, !mouseOverPanel else { hiddenTicks = 0; return false }
        hiddenTicks += 1
        return hiddenTicks >= Self.ticksToClose
    }
}

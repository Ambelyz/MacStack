import AppKit

/// Where the hover name bubble goes, in the bar's own coordinates (origin top-left, y down).
enum TooltipPlacement {
    static let gap: CGFloat = 6
    static let height: CGFloat = 26
    private static let hPadding: CGFloat = 10

    static func width(for name: String, maxWidth: CGFloat? = nil) -> CGFloat {
        let font = NSFont.systemFont(ofSize: 12, weight: .medium)
        let w = ceil((name as NSString).size(withAttributes: [.font: font]).width) + 2 * hPadding
        return maxWidth.map { min(w, $0) } ?? w
    }

    /// Above the tile for a bottom Dock, beside the bar (away from the Dock) for side Docks, clamped inside the
    /// visible screen. `container` is the bar frame in screen coordinates.
    static func origin(tile: CGRect, size: CGSize, container: CGRect, visible: CGRect, position: DockPosition) -> CGPoint {
        let margin: CGFloat = 8
        switch position {
        case .bottom:
            let lo = visible.minX + margin - container.minX
            let hi = visible.maxX - margin - size.width - container.minX
            return CGPoint(x: min(max(tile.midX - size.width / 2, lo), max(lo, hi)), y: -(size.height + gap))
        case .left, .right:
            // Container y runs down while screen y runs up.
            let lo = container.maxY - visible.maxY + margin
            let hi = container.maxY - visible.minY - margin - size.height
            let y = min(max(tile.midY - size.height / 2, lo), max(lo, hi))
            return CGPoint(x: position == .left ? container.width + gap : -(size.width + gap), y: y)
        }
    }
}

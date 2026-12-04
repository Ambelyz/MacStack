import AppKit
import SwiftUI

final class FloatingPanel: NSPanel {
    /// Transparent margin: the materialize blur (18pt, spreads ~2x) plus the 28pt slide, or the shadow (radius 20 + y 10), must not be clipped.
    static let padding: CGFloat = 64
    /// Vertical bars show their tooltip beside the bar, so the side away from the Dock needs more room.
    static let farSideInset: CGFloat = 156
    static let barPadding: CGFloat = 14
    static let tileSpacing: CGFloat = 12
    static let gearSize: CGFloat = 32
    static let separatorThickness: CGFloat = 1
    static let emptyMinLength: CGFloat = 220
    static let overflowMargin: CGFloat = 32
    static let cardRadius: CGFloat = 28
    static let folderPadding: CGFloat = 16
    static let folderTitleHeight: CGFloat = 28
    static let folderSpacing: CGFloat = 12
    static let folderMinWidth: CGFloat = 160
    private static let nameHeight: CGFloat = 20
    private static let nameExtraWidth: CGFloat = 16

    var onCancel: (() -> Void)?

    static func insets(for position: DockPosition) -> EdgeInsets {
        EdgeInsets(top: padding, leading: position == .right ? farSideInset : padding,
                   bottom: padding, trailing: position == .left ? farSideInset : padding)
    }

    /// Visible container frame -> panel frame (adds the transparent insets).
    static func outset(_ r: CGRect, position: DockPosition) -> CGRect {
        let i = insets(for: position)
        return CGRect(x: r.minX - i.leading, y: r.minY - i.bottom,
                      width: r.width + i.leading + i.trailing, height: r.height + i.top + i.bottom)
    }

    /// Panel frame -> visible container frame.
    static func inset(_ r: CGRect, position: DockPosition) -> CGRect {
        let i = insets(for: position)
        return CGRect(x: r.minX + i.leading, y: r.minY + i.bottom,
                      width: r.width - i.leading - i.trailing, height: r.height - i.top - i.bottom)
    }

    static func tileSize(iconSize: CGFloat, showNames: Bool) -> CGSize {
        showNames ? CGSize(width: iconSize + nameExtraWidth, height: iconSize + nameHeight)
                  : CGSize(width: iconSize, height: iconSize)
    }

    /// Bar size across its axis.
    static func thickness(iconSize: CGFloat, showNames: Bool, horizontal: Bool) -> CGFloat {
        let t = tileSize(iconSize: iconSize, showNames: showNames)
        return (horizontal ? t.height : t.width) + 2 * barPadding
    }

    /// Dock-like continuous radius.
    static func barRadius(thickness: CGFloat) -> CGFloat { thickness / 2.6 }

    /// Uncapped bar length: padding, tiles, separator and gear with even spacing.
    static func barLength(count: Int, iconSize: CGFloat, showNames: Bool, horizontal: Bool) -> CGFloat {
        guard count > 0 else { return emptyMinLength }
        let t = tileSize(iconSize: iconSize, showNames: showNames)
        let along = horizontal ? t.width : t.height
        return 2 * barPadding + CGFloat(count) * along + CGFloat(count + 1) * tileSpacing + separatorThickness + gearSize
    }

    static func maxBarLength(horizontal: Bool, visible: CGSize) -> CGFloat {
        (horizontal ? visible.width : visible.height) - overflowMargin
    }

    /// Visible container size (without the transparent insets), never larger than the visible screen.
    static func folderColumns(count: Int) -> Int { max(1, count) }

    /// Inline folder card: one horizontal row of apps, scrolling when it exceeds the screen width.
    static func folderCardSize(count: Int, iconSize: CGFloat, showNames: Bool, visible: CGSize) -> CGSize {
        let t = tileSize(iconSize: iconSize, showNames: showNames)
        let appsInRow = folderColumns(count: count)
        let w = max(CGFloat(appsInRow) * t.width + CGFloat(appsInRow - 1) * folderSpacing + 2 * folderPadding, folderMinWidth)
        let h = 2 * folderPadding + t.height
        return CGSize(width: min(w, visible.width - overflowMargin), height: min(h, visible.height - overflowMargin))
    }

    /// `openFolderApps` is the app count of the folder card when one is open.
    static func contentSize(count: Int, iconSize: CGFloat, showNames: Bool,
                            openFolderApps: Int? = nil, position: DockPosition, visible: CGSize) -> CGSize {
        if let n = openFolderApps {
            return folderCardSize(count: n, iconSize: iconSize, showNames: showNames, visible: visible)
        }
        let horizontal = position == .bottom
        let length = min(barLength(count: count, iconSize: iconSize, showNames: showNames, horizontal: horizontal),
                         maxBarLength(horizontal: horizontal, visible: visible))
        let t = thickness(iconSize: iconSize, showNames: showNames, horizontal: horizontal)
        return horizontal ? CGSize(width: length, height: t) : CGSize(width: t, height: length)
    }

    init<Content: View>(rootView: Content) {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        let host = NSHostingView(rootView: rootView)
        host.sizingOptions = []
        contentView = host
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func cancelOperation(_ sender: Any?) { onCancel?() }
}

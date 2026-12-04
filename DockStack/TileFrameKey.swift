import SwiftUI

/// Tile frames in the bar's coordinate space, so the tooltip can sit next to the hovered tile.
struct TileFrameKey: PreferenceKey {
    static let defaultValue: [String: CGRect] = [:]
    static func reduce(value: inout [String: CGRect], nextValue: () -> [String: CGRect]) {
        value.merge(nextValue()) { _, new in new }
    }
}

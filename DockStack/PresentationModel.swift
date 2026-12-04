import Foundation
import Observation

@MainActor @Observable
final class PresentationModel {
    var isPresented = false
    // Refreshed on each present(); drive the settings status row, gear badge and the Dock-edge animation axis.
    var axTrusted = true
    var anchorDegraded = false
    var position: DockPosition = .bottom
    /// Folder shown inline in place of the bar, and whether its title should grab focus (just created / renaming).
    var openFolder: UUID?
    var focusTitle = false
    /// The bar's frame in screen coordinates, for placing the hover tooltip.
    var contentFrame = CGRect.zero

    var showsStatus: Bool { !axTrusted || anchorDegraded }
    /// Visible area of the panel's screen; caps the bar length.
    var visibleFrame = CGRect(x: 0, y: 0, width: 1440, height: 900)
    var visibleSize: CGSize { visibleFrame.size }
}

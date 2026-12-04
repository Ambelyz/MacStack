import Foundation

/// Closes the panel once the cursor has been away from both the panel and the Dock band for `hideDelay`.
struct CursorHideDecider {
    let hideDelay: TimeInterval
    private var outsideSince: TimeInterval?

    init(hideDelay: TimeInterval) { self.hideDelay = hideDelay }

    mutating func tick(alive: Bool, now: TimeInterval) -> Bool {
        guard !alive else { outsideSince = nil; return false }
        guard let since = outsideSince else { outsideSince = now; return false }
        return now - since >= hideDelay
    }
}

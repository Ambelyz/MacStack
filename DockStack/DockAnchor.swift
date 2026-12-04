import AppKit
import ApplicationServices
import os

private let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "DockStack", category: "anchor")

@MainActor
enum DockAnchor {
    enum AnchorState {
        case ok(CGRect)
        /// The tile exists but the Dock is auto-hidden (frame off-screen): only the position along the Dock is usable.
        case offscreen(CGRect)
        case untrusted
        case degraded(reason: String)
    }

    private struct Abort: Error { let reason: String }
    private struct Offscreen: Error { let frame: CGRect }

    private static let budget: TimeInterval = 0.3
    private static var reportedDegraded = false
    // Cached so the Dock-hide follower can poll one tile without re-walking the Dock tree.
    private static var ownItem: AXUIElement?

    enum QuickFrame {
        case frame(CGRect)
        case invalid
        case failed
    }

    /// Cheap read of our cached Dock tile frame (no plausibility check: a hidden Dock is off-screen).
    static func quickFrame() -> QuickFrame {
        guard let item = ownItem else { return .invalid }
        AXUIElementSetMessagingTimeout(item, 0.05)
        var pos = CGPoint.zero
        var size = CGSize.zero
        let e1 = readValue(item, "AXPosition", .cgPoint, &pos)
        let e2 = e1 == .success ? readValue(item, "AXSize", .cgSize, &size) : e1
        if e1 == .invalidUIElement || e2 == .invalidUIElement { ownItem = nil; return .invalid }
        guard e2 == .success, let frame = appKitFrame(pos, size) else { return .failed }
        return .frame(frame)
    }

    private static func readValue(_ item: AXUIElement, _ name: String, _ type: AXValueType, _ out: UnsafeMutableRawPointer) -> AXError {
        var value: CFTypeRef?
        let err = AXUIElementCopyAttributeValue(item, name as CFString, &value)
        guard err == .success else { return err }
        guard let value, CFGetTypeID(value) == AXValueGetTypeID(),
              AXValueGetValue(unsafeDowncast(value as AnyObject, to: AXValue.self), type, out) else { return .illegalArgument }
        return .success
    }

    private static func appKitFrame(_ pos: CGPoint, _ size: CGSize) -> CGRect? {
        guard let primary = NSScreen.screens.first else { return nil }
        // AX uses a top-left origin on the primary screen; AppKit is bottom-left.
        return CGRect(x: pos.x, y: primary.frame.maxY - (pos.y + size.height), width: size.width, height: size.height)
    }

    /// Our Dock icon frame in AppKit coordinates, with the reason when unavailable.
    static func ownIconFrame(target: (url: URL, title: String)? = nil) -> AnchorState {
        guard AccessibilityPrompt.isTrusted else {
            log.notice("Icon frame unavailable: accessibility not trusted")
            return .untrusted
        }
        do {
            return .ok(try locate(target))
        } catch let hidden as Offscreen {
            return .offscreen(hidden.frame)
        } catch {
            let reason = (error as? Abort)?.reason ?? "\(error)"
            // Error once per session; repeats would flood the log on every open.
            if reportedDegraded { log.notice("Anchor degraded: \(reason, privacy: .public)") }
            else { log.error("Anchor degraded: \(reason, privacy: .public)"); reportedDegraded = true }
            return .degraded(reason: reason)
        }
    }

    nonisolated static func isSane(_ frame: CGRect, screens: [CGRect]) -> Bool {
        frame.width > 0 && frame.height > 0 && screens.contains { $0.intersects(frame) }
    }

    private static func locate(_ target: (url: URL, title: String)?) throws -> CGRect {
        guard let dock = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first else {
            throw Abort(reason: "Dock not running")
        }
        let deadline = Date().addingTimeInterval(budget)
        let root = AXUIElementCreateApplication(dock.processIdentifier)
        AXUIElementSetMessagingTimeout(root, 0.2)

        var name = target?.title ?? FileManager.default.displayName(atPath: Bundle.main.bundleURL.path)
        if target == nil, name.hasSuffix(".app") { name.removeLast(4) }
        let ownPath = normalized(target?.url ?? Bundle.main.bundleURL)
        var byTitle: AXUIElement?
        var byURL: AXUIElement?
        outer: for list in try children(of: root, deadline) {
            for item in try children(of: list, deadline) {
                if let url = try attribute(item, "AXURL", deadline) as? URL, normalized(url) == ownPath { byURL = item; break outer }
                if byTitle == nil, try attribute(item, "AXTitle", deadline) as? String == name { byTitle = item }
            }
        }
        if byURL == nil, byTitle != nil { log.notice("Dock item matched by title only") }
        ownItem = byURL ?? byTitle
        guard let item = byURL ?? byTitle else { throw Abort(reason: "Dock item not found") }

        var pos = CGPoint.zero
        var size = CGSize.zero
        guard try axValue(item, "AXPosition", .cgPoint, &pos, deadline),
              try axValue(item, "AXSize", .cgSize, &size, deadline),
              let frame = appKitFrame(pos, size) else { throw Abort(reason: "position/size unreadable") }
        guard isSane(frame, screens: NSScreen.screens.map(\.frame)) else { throw Offscreen(frame: frame) }
        return frame
    }

    private static func normalized(_ url: URL) -> String {
        url.resolvingSymlinksInPath().standardizedFileURL.path
    }

    private static func attribute(_ el: AXUIElement, _ name: String, _ deadline: Date) throws -> CFTypeRef? {
        guard Date() < deadline else { throw Abort(reason: "deadline exceeded") }
        var value: CFTypeRef?
        let err = AXUIElementCopyAttributeValue(el, name as CFString, &value)
        switch err {
        case .success: return value
        case .noValue, .attributeUnsupported: return nil
        case .apiDisabled, .cannotComplete: throw Abort(reason: "AX error \(err.rawValue) reading \(name)")
        default:
            log.error("Unexpected AX error \(err.rawValue) reading \(name, privacy: .public)")
            return nil
        }
    }

    private static func children(of el: AXUIElement, _ deadline: Date) throws -> [AXUIElement] {
        let kids = try attribute(el, "AXChildren", deadline) as? [AXUIElement] ?? []
        // The root's timeout does not cover child elements.
        for kid in kids { AXUIElementSetMessagingTimeout(kid, 0.2) }
        return kids
    }

    private static func axValue(_ el: AXUIElement, _ name: String, _ type: AXValueType, _ out: UnsafeMutableRawPointer, _ deadline: Date) throws -> Bool {
        guard let v = try attribute(el, name, deadline), CFGetTypeID(v) == AXValueGetTypeID() else { return false }
        return AXValueGetValue(unsafeDowncast(v as AnyObject, to: AXValue.self), type, out)
    }
}

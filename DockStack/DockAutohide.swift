import Foundation
import os

private let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "DockStack", category: "autohide")

/// Keeps an auto-hiding Dock up while a card is open: System Events applies the change live (no Dock restart),
/// and turning it back on at close slides the Dock away together with the card.
enum DockAutohide {
    private static let flag = "dockstack.autohideSuspended"
    private static var defaults: UserDefaults { .standard }

    static func suspend() {
        guard !defaults.bool(forKey: flag) else { return }
        defaults.set(true, forKey: flag)
        set(false)
    }

    static func restore() {
        guard defaults.bool(forKey: flag) else { return }
        defaults.set(false, forKey: flag)
        set(true)
    }

    /// After a crash or force-quit while a card was open, the user's auto-hide must come back.
    static func restoreIfNeeded() { restore() }

    private static func set(_ on: Bool) {
        let tool = Process()
        tool.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        tool.arguments = ["-e", "tell application \"System Events\" to set autohide of dock preferences to \(on)"]
        do { try tool.run() } catch { log.error("Could not set Dock auto-hide: \(error.localizedDescription, privacy: .public)") }
    }
}

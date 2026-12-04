import ApplicationServices
import Foundation
import os

private let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "DockStack", category: "ax")

@MainActor
enum AccessibilityPrompt {
    private static let promptedKey = "dockstack.axPrompted"

    static var isTrusted: Bool { AXIsProcessTrusted() }

    /// Non-blocking system prompt, at most once ever (persisted) so we never nag on each launch.
    static func requestOnce() {
        guard !isTrusted else { return }
        guard !AppPreferences.defaults.bool(forKey: promptedKey) else {
            log.notice("AX prompt already shown once; not asking again")
            return
        }
        AppPreferences.defaults.set(true, forKey: promptedKey)
        // Literal: the kAXTrustedCheckOptionPrompt global is rejected by Swift 6 concurrency checking.
        let options = ["AXTrustedCheckOptionPrompt": true] as [String: Any] as CFDictionary
        let trusted = AXIsProcessTrustedWithOptions(options)
        log.notice("AX prompt requested; trusted = \(trusted, privacy: .public)")
    }
}

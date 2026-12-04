import AppKit
import Observation
import os

private let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "DockStack", category: "glass")

/// Mirrors the Mac's Liquid Glass tint and accessibility display options, combined with our own overrides.
@MainActor @Observable
final class GlassPreferences {
    static let defaultTint = 0.5

    private(set) var systemTint = GlassPreferences.defaultTint
    private(set) var systemReduceTransparency = false
    private(set) var systemIncreaseContrast = false
    private(set) var systemReduceMotion = false
    @ObservationIgnored private let settings: SettingsStore
    @ObservationIgnored private var observers: [(center: NotificationCenter, token: NSObjectProtocol)] = []

    var style: GlassStyle {
        .resolve(systemTint: systemTint,
                 customTint: settings.glassMode == .custom ? settings.glassTint : nil,
                 systemReduceTransparency: systemReduceTransparency, forceReduceTransparency: settings.reduceTransparency == .always,
                 systemIncreaseContrast: systemIncreaseContrast, forceIncreaseContrast: settings.increaseContrast == .always)
    }

    var reduceMotion: Bool { systemReduceMotion || settings.reduceMotion == .always }

    init(settings: SettingsStore) {
        self.settings = settings
        refresh(force: true)
        let center = NSWorkspace.shared.notificationCenter
        let access = center.addObserver(forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification,
                                        object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        let theme = DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("AppleInterfaceThemeChangedNotification"), object: nil, queue: .main
        ) { [weak self] _ in MainActor.assumeIsolated { self?.refresh() } }
        observers = [(center, access), (DistributedNotificationCenter.default(), theme)]
    }

    /// `force` logs even when nothing changed (called on every present()).
    func refresh(force: Bool = false) {
        var tint = Self.defaultTint
        if let raw = UserDefaults.standard.object(forKey: "NSGlassTintAmount") {
            if let v = raw as? Double, v.isFinite { tint = min(max(v, 0), 1) }
            else { log.error("NSGlassTintAmount has an unexpected type; using \(Self.defaultTint)") }
        }
        let workspace = NSWorkspace.shared
        let reduce = workspace.accessibilityDisplayShouldReduceTransparency
        let contrast = workspace.accessibilityDisplayShouldIncreaseContrast
        let motion = workspace.accessibilityDisplayShouldReduceMotion
        guard force || tint != systemTint || reduce != systemReduceTransparency
                || contrast != systemIncreaseContrast || motion != systemReduceMotion else { return }
        systemTint = tint
        systemReduceTransparency = reduce
        systemIncreaseContrast = contrast
        systemReduceMotion = motion
        log.notice("Glass: tint \(tint, privacy: .public), reduceTransparency \(reduce, privacy: .public), increaseContrast \(contrast, privacy: .public), reduceMotion \(motion, privacy: .public)")
    }
}

import Foundation
import Observation
import os

private let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "DockStack", category: "settings")

/// All user preferences, persisted under "dockstack.*"; invalid stored values fall back to defaults.
@MainActor @Observable
final class SettingsStore {
    static let sizeRange: ClosedRange<CGFloat> = 48...128
    static let defaultSize: CGFloat = 56
    static let delayRange: ClosedRange<Double> = 0.1...3.0

    enum Key {
        static let iconSize = "dockstack.iconSize"
        static let showNames = "dockstack.showNames"
        static let showTooltips = "dockstack.showTooltips"
        static let glassMode = "dockstack.glassMode"
        static let glassTint = "dockstack.glassTint"
        static let reduceMotion = "dockstack.reduceMotion"
        static let increaseContrast = "dockstack.increaseContrast"
        static let reduceTransparency = "dockstack.reduceTransparency"
        static let closeWithDock = "dockstack.closeWithDock"
        static let hideDelay = "dockstack.hideDelay"
        static let openOnLaunch = "dockstack.openOnLaunch"
    }

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let dockDefaults: UserDefaults?

    var iconSize: CGFloat {
        didSet {
            let clamped = Self.clampSize(iconSize)
            if clamped != iconSize { iconSize = clamped; return }
            defaults.set(Double(clamped), forKey: Key.iconSize)
        }
    }
    var showNames: Bool { didSet { defaults.set(showNames, forKey: Key.showNames) } }
    var showTooltips: Bool { didSet { defaults.set(showTooltips, forKey: Key.showTooltips) } }
    var glassMode: GlassMode { didSet { defaults.set(glassMode.rawValue, forKey: Key.glassMode) } }
    var glassTint: Double {
        didSet {
            let clamped = min(max(glassTint, 0), 1)
            if clamped != glassTint { glassTint = clamped; return }
            defaults.set(clamped, forKey: Key.glassTint)
        }
    }
    var reduceMotion: FollowMode { didSet { defaults.set(reduceMotion.rawValue, forKey: Key.reduceMotion) } }
    var increaseContrast: FollowMode { didSet { defaults.set(increaseContrast.rawValue, forKey: Key.increaseContrast) } }
    var reduceTransparency: FollowMode { didSet { defaults.set(reduceTransparency.rawValue, forKey: Key.reduceTransparency) } }
    var closeWithDock: Bool { didSet { defaults.set(closeWithDock, forKey: Key.closeWithDock) } }
    /// nil = automatic (derived from the Dock's own auto-hide timing).
    var hideDelayOverride: Double? {
        didSet {
            guard let v = hideDelayOverride else { defaults.removeObject(forKey: Key.hideDelay); return }
            let clamped = min(max(v, Self.delayRange.lowerBound), Self.delayRange.upperBound)
            if clamped != v { hideDelayOverride = clamped; return }
            defaults.set(clamped, forKey: Key.hideDelay)
        }
    }
    var openOnLaunch: Bool { didSet { defaults.set(openOnLaunch, forKey: Key.openOnLaunch) } }

    init(defaults: UserDefaults = AppPreferences.defaults, dockDefaults: UserDefaults? = UserDefaults(suiteName: "com.apple.dock")) {
        self.defaults = defaults
        self.dockDefaults = dockDefaults
        iconSize = Self.load(Key.iconSize, defaults, default: Self.systemDefaultSize(dockDefaults)) { ($0 as? Double).flatMap { $0.isFinite ? Self.clampSize(CGFloat($0)) : nil } }
        showNames = Self.load(Key.showNames, defaults, default: false) { $0 as? Bool }
        showTooltips = Self.load(Key.showTooltips, defaults, default: true) { $0 as? Bool }
        glassMode = Self.load(Key.glassMode, defaults, default: .auto) { ($0 as? String).flatMap(GlassMode.init(rawValue:)) }
        glassTint = Self.load(Key.glassTint, defaults, default: 0.5) { ($0 as? Double).flatMap { $0.isFinite ? min(max($0, 0), 1) : nil } }
        reduceMotion = Self.load(Key.reduceMotion, defaults, default: .system) { ($0 as? String).flatMap(FollowMode.init(rawValue:)) }
        increaseContrast = Self.load(Key.increaseContrast, defaults, default: .system) { ($0 as? String).flatMap(FollowMode.init(rawValue:)) }
        reduceTransparency = Self.load(Key.reduceTransparency, defaults, default: .system) { ($0 as? String).flatMap(FollowMode.init(rawValue:)) }
        closeWithDock = Self.load(Key.closeWithDock, defaults, default: true) { $0 as? Bool }
        hideDelayOverride = Self.load(Key.hideDelay, defaults, default: nil) {
            ($0 as? Double).flatMap { $0.isFinite ? min(max($0, Self.delayRange.lowerBound), Self.delayRange.upperBound) : nil }
        }
        openOnLaunch = Self.load(Key.openOnLaunch, defaults, default: true) { $0 as? Bool }
    }

    /// The Dock's tile size (snapped to the slider step), as used for new installs and "Réinitialiser".
    func resetIconSize() {
        iconSize = Self.systemDefaultSize(dockDefaults)
        defaults.removeObject(forKey: Key.iconSize)
    }

    func refreshFromPersistence() {
        iconSize = Self.load(Key.iconSize, defaults, default: Self.systemDefaultSize(dockDefaults)) {
            ($0 as? Double).flatMap { $0.isFinite ? Self.clampSize(CGFloat($0)) : nil }
        }
        showNames = Self.load(Key.showNames, defaults, default: false) { $0 as? Bool }
        showTooltips = Self.load(Key.showTooltips, defaults, default: true) { $0 as? Bool }
        glassMode = Self.load(Key.glassMode, defaults, default: .auto) { ($0 as? String).flatMap(GlassMode.init(rawValue:)) }
        glassTint = Self.load(Key.glassTint, defaults, default: 0.5) { ($0 as? Double).flatMap { $0.isFinite ? min(max($0, 0), 1) : nil } }
        reduceMotion = Self.load(Key.reduceMotion, defaults, default: .system) { ($0 as? String).flatMap(FollowMode.init(rawValue:)) }
        increaseContrast = Self.load(Key.increaseContrast, defaults, default: .system) { ($0 as? String).flatMap(FollowMode.init(rawValue:)) }
        reduceTransparency = Self.load(Key.reduceTransparency, defaults, default: .system) { ($0 as? String).flatMap(FollowMode.init(rawValue:)) }
        closeWithDock = Self.load(Key.closeWithDock, defaults, default: true) { $0 as? Bool }
        hideDelayOverride = Self.load(Key.hideDelay, defaults, default: nil) {
            ($0 as? Double).flatMap { $0.isFinite ? min(max($0, Self.delayRange.lowerBound), Self.delayRange.upperBound) : nil }
        }
        openOnLaunch = Self.load(Key.openOnLaunch, defaults, default: true) { $0 as? Bool }
    }

    private static func load<T>(_ key: String, _ defaults: UserDefaults, default value: T, _ transform: (Any) -> T?) -> T {
        guard let raw = defaults.object(forKey: key) else { return value }
        if let v = transform(raw) { return v }
        log.error("Stored \(key, privacy: .public) has an unexpected type or value; using default")
        return value
    }

    private static func systemDefaultSize(_ dockDefaults: UserDefaults?) -> CGFloat {
        let (size, fromDock) = defaultSize(dockTileSize: dockDefaults?.object(forKey: "tilesize"))
        log.notice("Default icon size \(size, privacy: .public) from \(fromDock ? "Dock tilesize" : "fallback", privacy: .public)")
        return size
    }

    /// New installs match the system Dock's tile size (snapped to the slider step); a stored value always wins.
    static func defaultSize(dockTileSize raw: Any?) -> (size: CGFloat, fromDock: Bool) {
        guard let v = raw as? Double, v.isFinite else { return (Self.defaultSize, false) }
        let step: CGFloat = 8
        let snapped = (CGFloat(v) / step).rounded() * step
        return (clampSize(snapped), true)
    }

    private static func clampSize(_ v: CGFloat) -> CGFloat { min(max(v, sizeRange.lowerBound), sizeRange.upperBound) }
}

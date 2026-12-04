import Foundation
import os

/// All MacStack instances read and write the same layout and appearance settings.
enum AppPreferences {
    static let suiteName = "com.example.DockStack"
    nonisolated(unsafe) static let defaults = UserDefaults(suiteName: suiteName) ?? .standard
    static let storeChanged = Notification.Name("com.example.DockStack.storeChanged")
    static let dockOpening = Notification.Name("com.example.DockStack.dockOpening")
}

private let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "DockStack", category: "storage")

enum StackStorage {
    static let itemsKey = "dockstack.items"
    static let corruptKey = "dockstack.items.corrupt"
    /// Legacy flat list; never modified so a downgrade still works.
    static let legacyKey = "dockstack.bundleIDs"
    static let initialDockID = UUID(uuidString: "B005E000-0000-4000-8000-000000000001")!
    static var initialLayout: StackLayout {
        StackLayout(items: [.folder(StackFolder(id: initialDockID, name: "Bureau", bundleIDs: []))])
    }

    static func load(from defaults: UserDefaults) -> StackLayout {
        if let raw = defaults.object(forKey: itemsKey) {
            do {
                guard let data = raw as? Data else { throw CocoaError(.coderReadCorrupt) }
                var layout = StackLayout(items: try JSONDecoder().decode([StackItem].self, from: data))
                layout.normalize()
                return layout
            } catch {
                log.error("Stored items are corrupt (\(error.localizedDescription, privacy: .public)); backing up to \(corruptKey, privacy: .public)")
                defaults.set(raw, forKey: corruptKey)
            }
        }
        var layout = legacyLayout(defaults) ?? initialLayout
        layout.normalize()
        save(layout, to: defaults)
        return layout
    }

    static func save(_ layout: StackLayout, to defaults: UserDefaults) {
        do {
            defaults.set(try JSONEncoder().encode(layout.items), forKey: itemsKey)
        } catch {
            log.error("Could not save items: \(error.localizedDescription, privacy: .public)")
        }
    }

    private static func legacyLayout(_ defaults: UserDefaults) -> StackLayout? {
        guard let raw = defaults.object(forKey: legacyKey) else { return nil }
        guard let ids = raw as? [String] else {
            log.error("Legacy bundle IDs have an unexpected type; using initial dock")
            return nil
        }
        return StackLayout(items: ids.map { .app($0) })
    }
}

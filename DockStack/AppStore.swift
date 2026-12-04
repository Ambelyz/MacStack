import AppKit
import Observation
import SwiftUI
import os

private let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "DockStack", category: "launch")

@MainActor @Observable
final class AppStore {
    private(set) var items: [ResolvedItem] = []
    /// Bumped on every rebuild so the view can re-run its layout.
    private(set) var revision = 0
    /// Inline banner text (errors and drop feedback), cleared after a few seconds.
    private(set) var lastError: String?
    private var layout: StackLayout
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var errorTask: Task<Void, Never>?

    /// Every app in the stack, top level and folders, for drop de-duplication.
    var bundleIDs: Set<String> { Set(layout.allBundleIDs) }

    init(defaults: UserDefaults = AppPreferences.defaults) {
        self.defaults = defaults
        layout = StackStorage.load(from: defaults)
        reload()
    }

    var folders: [ResolvedFolder] {
        items.compactMap { if case .folder(let f) = $0 { f } else { nil } }
    }

    func folder(id: UUID?) -> ResolvedFolder? {
        guard let id else { return nil }
        return folders.first { $0.id == id }
    }

    /// Returns the IDs that Launch Services cannot resolve (not added).
    @discardableResult
    func add(bundleIDs new: [String], intoFolder folder: UUID? = nil) -> [String] {
        let fresh = new.filter { !layout.contains($0) }
        let unresolved = fresh.filter { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) == nil }
        layout.addApps(fresh.filter { !unresolved.contains($0) }, toFolder: folder)
        persist()
        return unresolved
    }

    /// Adds accepted IDs and shows feedback; returns true when the caller should surface the panel.
    @discardableResult
    func handleDrop(_ result: DropResult, intoFolder folder: UUID? = nil) -> Bool {
        let unresolved = add(bundleIDs: result.accepted, intoFolder: folder)
        let message = result.message(unresolved: unresolved)
        if let message { show(message) }
        return !result.accepted.isEmpty || message != nil
    }

    func remove(_ entry: AppEntry) { edit { $0.removeApp(entry.bundleID) } }
    func removeLink(_ id: UUID) { edit { $0.removeLink(id) } }

    /// Imports Chrome (.crwebloc) and macOS (.webloc) shortcuts, retaining their file metadata.
    func addShortcuts(from sources: [URL], intoDock dock: UUID) {
        var added = 0
        var ignored = 0
        let root = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("DockStack/Shortcuts", isDirectory: true)

        for source in sources {
            guard source.isFileURL,
                  ["crwebloc", "webloc"].contains(source.pathExtension.lowercased()),
                  let data = try? Data(contentsOf: source),
                  let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any],
                  let rawURL = plist["URL"] as? String,
                  let webURL = URL(string: rawURL),
                  ["http", "https"].contains(webURL.scheme?.lowercased() ?? ""),
                  webURL.host != nil else {
                ignored += 1
                continue
            }

            let id = UUID()
            let directory = root.appendingPathComponent(id.uuidString, isDirectory: true)
            let destination = directory.appendingPathComponent(source.lastPathComponent)
            do {
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                try FileManager.default.copyItem(at: source, to: destination)
                let name = source.deletingPathExtension().lastPathComponent
                edit { $0.addLink(name: name, url: webURL.absoluteString, shortcutPath: destination.path, toDock: dock) }
                added += 1
            } catch {
                ignored += 1
                log.error("Could not import shortcut \(source.lastPathComponent, privacy: .private): \(error.localizedDescription, privacy: .public)")
            }
        }

        guard added > 0 || ignored > 0 else { return }
        let result = added == 1 ? "1 raccourci ajouté" : "\(added) raccourcis ajoutés"
        show(ignored == 0 ? result : "\(result) · \(ignored) ignoré(s)")
    }

    func open(_ link: StackLink) {
        guard let fileURL = link.fileURL else { return show("Raccourci invalide : \(link.name)") }
        guard NSWorkspace.shared.open(fileURL) else { show("Impossible d'ouvrir \(link.name)"); return }
    }

    func createFolder(with entry: AppEntry) -> UUID? {
        var id: UUID?
        edit { id = $0.createFolder(with: [entry.bundleID]) }
        return id
    }

    /// Top-level apps (the main bar), for the manager.
    /// What the panel bar shows: apps only. Docks live on the macOS Dock (see DockTileSync).
    var barItems: [ResolvedItem] { items.filter { if case .folder = $0 { false } else { true } } }
    var mainApps: [AppEntry] { items.compactMap { if case .app(let e) = $0 { e } else { nil } } }

    /// Stored app count of a dock, including apps that are currently unresolved.
    func storedAppCount(of dock: UUID) -> Int {
        for case .folder(let f) in layout.items where f.id == dock { return f.bundleIDs.count }
        return 0
    }

    func storedShortcutCount(of dock: UUID) -> Int {
        for case .folder(let f) in layout.items where f.id == dock { return f.shortcuts.count }
        return 0
    }

    @discardableResult
    func createDock(name: String = StackLayout.defaultName) -> UUID {
        var id = UUID()
        edit { id = $0.createDock(name: name) }
        return id
    }

    func updateDock(_ dock: UUID, name: String? = nil, symbol: String? = nil,
                    colorHex: String? = nil, logoMode: DockLogoMode? = nil) {
        edit { $0.updateDock(dock, name: name, symbol: symbol, colorHex: colorHex, logoMode: logoMode) }
    }

    func moveApp(_ entry: AppEntry, toDock dock: UUID?) { edit { $0.moveApp(entry.bundleID, toDock: dock) } }
    func moveDock(from source: Int, to destination: Int) { edit { $0.moveDock(from: source, to: destination) } }

    func addToFolder(_ folder: UUID, app entry: AppEntry) { edit { $0.addToFolder(folder, app: entry.bundleID) } }
    func takeOut(_ entry: AppEntry) { edit { $0.takeOut(entry.bundleID) } }
    func rename(_ folder: UUID, to name: String) { edit { $0.rename(folder, to: name) } }
    func deleteFolder(_ folder: UUID) { edit { $0.deleteFolder(folder) } }

    private func edit(_ change: (inout StackLayout) -> Void) {
        change(&layout)
        persist()
    }

    /// Returns false on failure; the error is logged and shown inline.
    func launch(_ entry: AppEntry) async -> Bool {
        // Re-resolve: the app may have moved or been deleted since the list was built.
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: entry.bundleID) else {
            log.error("Launch: \(entry.bundleID, privacy: .public) no longer resolves")
            reload()
            show("\(entry.name) introuvable")
            return false
        }
        do {
            _ = try await NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
            return true
        } catch {
            if (error as? CocoaError)?.code == .userCancelled { return true }
            let reason = (error as NSError).localizedFailureReason ?? "none"
            log.error("Launch of \(entry.bundleID, privacy: .public) failed: \(error.localizedDescription, privacy: .public) (\(reason, privacy: .public))")
            show("Impossible d'ouvrir \(entry.name)")
            return false
        }
    }

    func show(_ message: String) {
        withAnimation { lastError = message }
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested,
                             userInfo: [.announcement: message])
        errorTask?.cancel()
        errorTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(5))
            guard !Task.isCancelled else { return }
            withAnimation { self?.lastError = nil }
        }
    }

    private func persist() {
        StackStorage.save(layout, to: defaults)
        reload()
        DistributedNotificationCenter.default().post(name: AppPreferences.storeChanged, object: nil)
    }

    func refreshFromPersistence() {
        layout = StackStorage.load(from: defaults)
        reload()
    }

    // Unresolved IDs (app uninstalled) are hidden, not deleted, so they return if reinstalled.
    func reload() {
        func resolve(_ id: String) -> AppEntry? {
            guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else {
                log.notice("No app found for \(id, privacy: .public); hidden")
                return nil
            }
            var name = FileManager.default.displayName(atPath: url.path)
            if name.hasSuffix(".app") { name.removeLast(4) }
            return AppEntry(bundleID: id, url: url, name: name)
        }
        items = layout.items.compactMap { item in
            switch item {
            case .app(let id): resolve(id).map { .app($0) }
            case .link(let l): .link(l)
            case .folder(let f):
                .folder(ResolvedFolder(id: f.id, name: f.name, symbol: f.symbol, colorHex: f.colorHex,
                                       logoMode: f.logoMode, apps: f.bundleIDs.compactMap(resolve), shortcuts: f.shortcuts))
            }
        }
        revision += 1
    }
}

import AppKit
import Observation
import os

private let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "DockStack", category: "docktiles")

/// Keeps one small `<name>.dockstack` file per dock, pinned in the Dock with the dock's logo as its icon.
/// A click opens the file in the already-running DockStack, so no app has to launch.
@MainActor
final class DockTileSync {
    private static let idPrefix = "com.example.DockStack.dock."
    static let root = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("DockStack/Docks", isDirectory: true)

    private let store: AppStore
    private var task: Task<Void, Never>?
    private var workspaceObserver: NSObjectProtocol?

    init(store: AppStore) {
        self.store = store
        schedule(after: .seconds(1))
        observe()
        workspaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.schedule(after: .seconds(1)) }
        }
    }

    private func observe() {
        withObservationTracking { _ = store.revision } onChange: { [weak self] in
            Task { @MainActor in
                self?.schedule(after: .seconds(1.5)) // debounce: typing a name edits on every keystroke
                self?.observe()
            }
        }
    }

    private func schedule(after delay: Duration) {
        task?.cancel()
        task = Task { [weak self] in
            try? await Task.sleep(for: delay)
            if !Task.isCancelled { self?.sync() }
        }
    }

    private func sync() {
        var tiles: [(url: URL, name: String)] = []
        var iconsChanged = false
        for dock in store.folders {
            do {
                let result = try writeDockFile(dock)
                iconsChanged = iconsChanged || result.iconChanged
                tiles.append((result.url, dock.name))
            } catch {
                log.error("Could not write the Dock tile for \(dock.name, privacy: .public): \(error.localizedDescription, privacy: .public)")
            }
        }
        retireHelpers(keeping: Set(tiles.map { $0.url.standardizedFileURL.path }))
        let prefsChanged = updateDockPrefs(tiles)
        if prefsChanged || iconsChanged {
            log.notice("Dock tiles changed (\(tiles.count)); restarting the Dock")
            restartDock()
        }
    }

    // MARK: Dock files

    private func writeDockFile(_ dock: ResolvedFolder) throws -> (url: URL, iconChanged: Bool) {
        let fm = FileManager.default
        let parent = Self.root.appendingPathComponent(dock.id.uuidString, isDirectory: true)
        try fm.createDirectory(at: parent, withIntermediateDirectories: true)
        let file = Self.fileURL(id: dock.id, name: dock.name)
        let id = dock.id.uuidString
        var written = false
        // Rewriting would drop the custom icon, so only write when the content differs.
        if (try? String(contentsOf: file, encoding: .utf8)) != id {
            try id.write(to: file, atomically: true, encoding: .utf8)
            written = true
        }
        // Without this the Dock labels the tile "IA.dockstack".
        let extensionHidden = (try? file.resourceValues(forKeys: [.hasHiddenExtensionKey]))?.hasHiddenExtension ?? false
        if !extensionHidden {
            var file = file
            var values = URLResourceValues()
            values.hasHiddenExtension = true
            try file.setResourceValues(values)
        }
        let stampURL = parent.appendingPathComponent(".icon-stamp")
        let appStamp = dock.apps.prefix(4).map { "\($0.bundleID):\($0.url.path)" }.joined(separator: "|")
        let stamp = "\(dock.logoMode.rawValue)|\(dock.symbol)|\(dock.colorHex)|\(appStamp)"
        let iconChanged = written || !extensionHidden || (try? String(contentsOf: stampURL, encoding: .utf8)) != stamp
        if iconChanged {
            guard let image = NSImage(data: try Self.render(dock: dock, px: 1024)),
                  NSWorkspace.shared.setIcon(image, forFile: file.path, options: []) else { throw CocoaError(.fileWriteUnknown) }
            try stamp.write(to: stampURL, atomically: true, encoding: .utf8)
        }
        return (file, iconChanged)
    }

    /// Where the pinned `<name>.dockstack` file of a dock lives (the Dock tile is matched on it).
    static func fileURL(id: UUID, name: String) -> URL {
        root.appendingPathComponent(id.uuidString, isDirectory: true).appendingPathComponent("\(safeFileName(name)).dockstack")
    }

    private static func safeFileName(_ name: String) -> String {
        let safe = name
            .replacingOccurrences(of: "/", with: "⁄")
            .replacingOccurrences(of: ":", with: "–")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return safe.isEmpty ? "Dock" : safe
    }

    /// Cleans up what no longer belongs: the former per-dock app copies (quit, then trashed) and files of renamed or deleted docks.
    private func retireHelpers(keeping paths: Set<String>) {
        let fm = FileManager.default
        for app in NSWorkspace.shared.runningApplications where app.bundleIdentifier?.hasPrefix(Self.idPrefix) == true {
            app.terminate()
        }
        for parent in (try? fm.contentsOfDirectory(at: Self.root, includingPropertiesForKeys: [.isDirectoryKey])) ?? [] {
            if parent.pathExtension == "app" { try? Self.trash(parent); continue }
            guard (try? parent.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true else { continue }
            for item in (try? fm.contentsOfDirectory(at: parent, includingPropertiesForKeys: nil)) ?? [] {
                switch item.pathExtension {
                case "app":
                    let id = Bundle(url: item)?.bundleIdentifier
                    let running = id.map { NSRunningApplication.runningApplications(withBundleIdentifier: $0).contains { !$0.isTerminated } } ?? false
                    if !running { try? Self.trash(item) }
                case "dockstack" where !paths.contains(item.standardizedFileURL.path):
                    try? fm.removeItem(at: item)
                default: break
                }
            }
        }
    }

    private static func trash(_ url: URL) throws {
        var resultingURL: NSURL?
        try FileManager.default.trashItem(at: url, resultingItemURL: &resultingURL)
    }

    // MARK: Icon

    /// Writes either the selected symbol or the dock's app icons as an .icns via iconutil.
    private static func writeIcon(dock: ResolvedFolder, to icns: URL) throws {
        let fm = FileManager.default
        let set = fm.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).iconset", isDirectory: true)
        try fm.createDirectory(at: set, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: set) }
        let sizes: [(Int, String)] = [(16, "16x16"), (32, "16x16@2x"), (32, "32x32"), (64, "32x32@2x"), (128, "128x128"),
                                      (256, "128x128@2x"), (256, "256x256"), (512, "256x256@2x"), (512, "512x512"), (1024, "512x512@2x")]
        for (px, name) in sizes {
            try render(dock: dock, px: px).write(to: set.appendingPathComponent("icon_\(name).png"))
        }
        let tool = Process()
        tool.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
        tool.arguments = ["-c", "icns", "-o", icns.path, set.path]
        try tool.run()
        tool.waitUntilExit()
        guard tool.terminationStatus == 0 else { throw CocoaError(.fileWriteUnknown) }
    }

    private static func render(dock: ResolvedFolder, px: Int) throws -> Data {
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4,
                                         hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
              let gc = NSGraphicsContext(bitmapImageRep: rep) else { throw CocoaError(.fileWriteUnknown) }
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = gc
        let s = CGFloat(px) / 1024
        let body = NSRect(x: 100 * s, y: 100 * s, width: 824 * s, height: 824 * s)
        let path = NSBezierPath(roundedRect: body, xRadius: 185 * s, yRadius: 185 * s)
        if dock.logoMode == .appIcons && !dock.apps.isEmpty {
            NSColor(calibratedWhite: 0.18, alpha: 1).setFill()
            path.fill()
            let cell = 300 * s
            let positions: [(CGFloat, CGFloat)] = [(190, 530), (530, 530), (190, 190), (530, 190)]
            for (app, (x, y)) in zip(dock.apps.prefix(4), positions) {
                let icon = NSWorkspace.shared.icon(forFile: app.url.path)
                let rect = NSRect(x: x * s, y: y * s, width: cell, height: cell)
                let mask = NSBezierPath(roundedRect: rect, xRadius: 54 * s, yRadius: 54 * s)
                NSGraphicsContext.saveGraphicsState()
                mask.addClip()
                icon.draw(in: rect)
                NSGraphicsContext.restoreGraphicsState()
            }
        } else {
            let rgb = DockStyle.rgb(fromHex: dock.colorHex) ?? (0.04, 0.52, 1)
            let base = NSColor(red: rgb.r, green: rgb.g, blue: rgb.b, alpha: 1)
            NSGradient(starting: base.blended(withFraction: 0.28, of: .white) ?? base, ending: base)?.draw(in: path, angle: -90)
            NSColor.white.withAlphaComponent(0.25).setStroke()
            path.lineWidth = 3 * s
            path.stroke()
            let config = NSImage.SymbolConfiguration(pointSize: 380 * s, weight: .semibold)
                .applying(NSImage.SymbolConfiguration(paletteColors: [.white]))
            if let glyph = NSImage(systemSymbolName: dock.symbol, accessibilityDescription: nil)?.withSymbolConfiguration(config) {
                let size = glyph.size
                glyph.draw(in: NSRect(x: (CGFloat(px) - size.width) / 2, y: (CGFloat(px) - size.height) / 2, width: size.width, height: size.height))
            }
        }
        guard let data = rep.representation(using: .png, properties: [:]) else { throw CocoaError(.fileWriteUnknown) }
        return data
    }

    // MARK: Dock preferences

    private func updateDockPrefs(_ tiles: [(url: URL, name: String)]) -> Bool {
        let domain = "com.apple.dock" as CFString
        // Never write from a failed read: that would replace the user's whole Dock with just our tiles.
        guard let current = CFPreferencesCopyAppValue("persistent-apps" as CFString, domain) as? [[String: Any]] else {
            log.error("Could not read the Dock's persistent-apps; leaving the Dock untouched")
            return false
        }
        func bundleID(_ e: [String: Any]) -> String? { (e["tile-data"] as? [String: Any])?["bundle-identifier"] as? String }
        func path(_ e: [String: Any]) -> String {
            let data = e["tile-data"] as? [String: Any]
            let raw = (data?["file-data"] as? [String: Any])?["_CFURLString"] as? String
            return raw.flatMap(URL.init(string:))?.standardizedFileURL.path ?? raw ?? ""
        }
        // Compared by label and path only: the Dock rewrites other metadata of its tiles.
        func signature(_ e: [String: Any]) -> String {
            "\((e["tile-data"] as? [String: Any])?["file-label"] as? String ?? "")|\(path(e))"
        }
        let rootPath = Self.root.standardizedFileURL.path
        let testPath = Self.root.deletingLastPathComponent().appendingPathComponent("Test").standardizedFileURL.path
        // Ours: dock files, plus the former per-dock app copies and the early test tile (migration).
        func isOurs(_ e: [String: Any]) -> Bool {
            bundleID(e)?.hasPrefix(Self.idPrefix) == true || path(e).hasPrefix(rootPath) || path(e).hasPrefix(testPath)
        }
        let ours: [[String: Any]] = tiles.map { tile in
            let url = URL(fileURLWithPath: tile.url.path).absoluteString
            return ["tile-type": "file-tile",
                    "tile-data": ["file-label": tile.name, "file-type": 32,
                                  "file-data": ["_CFURLString": url, "_CFURLStringType": 15] as [String: Any]] as [String: Any]]
        }
        var entries = current.filter { !isOurs($0) }
        // Same place as before; else right after DockStack's own tile when it is pinned, else at the end of the apps.
        let at = current.firstIndex(where: isOurs).map { i in current[..<i].filter { !isOurs($0) }.count }
            ?? entries.firstIndex { bundleID($0) == Bundle.main.bundleIdentifier }.map { $0 + 1 }
            ?? entries.count
        entries.insert(contentsOf: ours, at: at)
        guard entries.map(signature) != current.map(signature) else { return false }
        CFPreferencesSetAppValue("persistent-apps" as CFString, entries as CFArray, domain)
        CFPreferencesAppSynchronize(domain)
        return true
    }

    private func restartDock() {
        let tool = Process()
        tool.executableURL = URL(fileURLWithPath: "/usr/bin/killall")
        tool.arguments = ["Dock"]
        do { try tool.run() } catch { log.error("Could not restart the Dock: \(error.localizedDescription, privacy: .public)") }
    }
}

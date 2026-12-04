import Foundation

/// Pure model of the bar. Invariants: an app appears at most once (top level or one dock);
/// docks may be empty (they are explicit user objects); names are trimmed, 1...40 chars.
struct StackLayout: Equatable {
    static let maxNameLength = 40
    static let defaultName = "Dock"

    var items: [StackItem]

    init(items: [StackItem] = []) { self.items = items }

    var allBundleIDs: [String] {
        items.flatMap { item -> [String] in
            switch item {
            case .app(let id): [id]
            case .folder(let f): f.bundleIDs
            case .link: []
            }
        }
    }

    func contains(_ app: String) -> Bool { allBundleIDs.contains(app) }

    static func normalizedName(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? defaultName : String(trimmed.prefix(maxNameLength))
    }

    /// Repairs anything loaded from disk: first occurrence of an app wins; unknown symbols/colors fall back.
    mutating func normalize() {
        var seen = Set<String>()
        items = items.compactMap { item in
            switch item {
            case .app(let id):
                return !id.isEmpty && seen.insert(id).inserted ? item : nil
            case .link:
                // Shortcuts now belong to docks; remove any former top-level entries.
                return nil
            case .folder(var f):
                f.bundleIDs = f.bundleIDs.filter { !$0.isEmpty && seen.insert($0).inserted }
                f.shortcuts = f.shortcuts.filter { $0.shortcutPath != nil }.map { link in
                    var link = link
                    link.name = Self.normalizedName(link.name)
                    return link
                }
                f.name = Self.normalizedName(f.name)
                f.symbol = DockStyle.validSymbol(f.symbol)
                f.colorHex = DockStyle.validColor(f.colorHex)
                return .folder(f)
            }
        }
    }

    /// Appends new apps (to a folder when given); apps already present anywhere are skipped.
    mutating func addApps(_ ids: [String], toFolder folder: UUID? = nil) {
        for id in ids where !contains(id) {
            if let folder, let i = folderIndex(folder), case .folder(var f) = items[i] {
                f.bundleIDs.append(id)
                items[i] = .folder(f)
            } else {
                items.append(.app(id))
            }
        }
    }

    mutating func removeApp(_ id: String) {
        detach(id, keeping: nil)
    }

    mutating func addLink(name: String, url: String, shortcutPath: String, toDock dock: UUID) {
        guard let i = folderIndex(dock), case .folder(var folder) = items[i] else { return }
        folder.shortcuts.append(StackLink(id: UUID(), name: Self.normalizedName(name), url: url, shortcutPath: shortcutPath))
        items[i] = .folder(folder)
    }

    mutating func removeLink(_ id: UUID) {
        items = items.compactMap { item in
            switch item {
            case .link(let link): return link.id == id ? nil : item
            case .folder(var folder):
                folder.shortcuts.removeAll { $0.id == id }
                return .folder(folder)
            case .app: return item
            }
        }
    }

    /// New folder at the place of the first listed app; the listed apps move into it. Nil if none is in the stack.
    @discardableResult
    mutating func createFolder(with ids: [String], name: String = defaultName, id: UUID = UUID()) -> UUID? {
        var unique = Set<String>()
        let apps = ids.filter { contains($0) && unique.insert($0).inserted }
        guard let first = apps.first else { return nil }
        let folder = StackItem.folder(StackFolder(id: id, name: Self.normalizedName(name), bundleIDs: apps))
        if let i = items.firstIndex(of: .app(first)) {
            items[i] = folder
        } else if let i = items.firstIndex(where: { if case .folder(let f) = $0 { f.bundleIDs.contains(first) } else { false } }) {
            items.insert(folder, at: i + 1)
        }
        for app in apps { detach(app, keeping: id) }
        return id
    }

    mutating func addToFolder(_ folder: UUID, app: String) {
        guard let i = folderIndex(folder) else { return }
        if case .folder(let f) = items[i], f.bundleIDs.contains(app) { return }
        guard contains(app) else { return }
        detach(app, keeping: folder)
        guard let j = folderIndex(folder), case .folder(var f) = items[j] else { return }
        f.bundleIDs.append(app)
        items[j] = .folder(f)
    }

    /// "Sortir du dossier": the app returns to the top level right after its folder.
    mutating func takeOut(_ app: String) {
        guard let i = items.firstIndex(where: { if case .folder(let f) = $0 { f.bundleIDs.contains(app) } else { false } }),
              case .folder(var f) = items[i] else { return }
        f.bundleIDs.removeAll { $0 == app }
        items[i] = .folder(f)
        items.insert(.app(app), at: i + 1)
    }

    mutating func rename(_ folder: UUID, to name: String) {
        guard let i = folderIndex(folder), case .folder(var f) = items[i] else { return }
        f.name = Self.normalizedName(name)
        items[i] = .folder(f)
    }

    /// The folder's apps take its place in order; nothing is uninstalled.
    mutating func deleteFolder(_ folder: UUID) {
        guard let i = folderIndex(folder), case .folder(let f) = items[i] else { return }
        items.replaceSubrange(i...i, with: f.bundleIDs.map { .app($0) })
    }

    /// A new, possibly empty dock at the end of the bar.
    @discardableResult
    mutating func createDock(name: String = defaultName, symbol: String = DockStyle.defaultSymbol,
                             colorHex: String = DockStyle.defaultColor, id: UUID = UUID()) -> UUID {
        items.append(.folder(StackFolder(id: id, name: Self.normalizedName(name), bundleIDs: [],
                                         symbol: DockStyle.validSymbol(symbol), colorHex: DockStyle.validColor(colorHex))))
        return id
    }

    mutating func updateDock(_ dock: UUID, name: String? = nil, symbol: String? = nil,
                             colorHex: String? = nil, logoMode: DockLogoMode? = nil) {
        guard let i = folderIndex(dock), case .folder(var f) = items[i] else { return }
        if let name { f.name = Self.normalizedName(name) }
        if let symbol { f.symbol = DockStyle.validSymbol(symbol) }
        if let colorHex { f.colorHex = DockStyle.validColor(colorHex) }
        if let logoMode { f.logoMode = logoMode }
        items[i] = .folder(f)
    }

    /// Moves an app already in the stack to a dock, or to the main bar (end) when `dock` is nil.
    mutating func moveApp(_ app: String, toDock dock: UUID?) {
        guard contains(app) else { return }
        if let dock {
            guard folderIndex(dock) != nil else { return }
            addToFolder(dock, app: app)
        } else {
            guard !items.contains(.app(app)) else { return }
            detach(app, keeping: nil)
            items.append(.app(app))
        }
    }

    /// Reorders docks among their own slots (index math as in `onMove`); apps stay where they are.
    mutating func moveDock(from source: Int, to destination: Int) {
        let slots = items.indices.filter { if case .folder = items[$0] { true } else { false } }
        guard slots.indices.contains(source), (0...slots.count).contains(destination) else { return }
        var docks = slots.map { items[$0] }
        let moved = docks.remove(at: source)
        docks.insert(moved, at: destination > source ? destination - 1 : destination)
        for (slot, dock) in zip(slots, docks) { items[slot] = dock }
    }

    private func folderIndex(_ id: UUID) -> Int? {
        items.firstIndex { if case .folder(let f) = $0 { f.id == id } else { false } }
    }

    /// Removes an app wherever it is, except inside the folder named by `keeping`.
    private mutating func detach(_ app: String, keeping: UUID?) {
        items = items.compactMap { item in
            switch item {
            case .app(let id): return id == app ? nil : item
            case .link: return item
            case .folder(var f):
                if f.id == keeping { return item }
                f.bundleIDs.removeAll { $0 == app }
                return .folder(f)
            }
        }
    }
}

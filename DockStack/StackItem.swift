import Foundation

enum DockLogoMode: String, Codable, Equatable, Sendable {
    case symbol
    case appIcons
}

/// A user-made dock: a named, colored logo holding apps. May be empty.
struct StackFolder: Codable, Equatable, Sendable, Identifiable {
    var id: UUID
    var name: String
    var bundleIDs: [String]
    var symbol: String
    var colorHex: String
    var logoMode: DockLogoMode
    var shortcuts: [StackLink]

    init(id: UUID, name: String, bundleIDs: [String],
         symbol: String = DockStyle.defaultSymbol, colorHex: String = DockStyle.defaultColor,
         logoMode: DockLogoMode = .symbol, shortcuts: [StackLink] = []) {
        self.id = id
        self.name = name
        self.bundleIDs = bundleIDs
        self.symbol = symbol
        self.colorHex = colorHex
        self.logoMode = logoMode
        self.shortcuts = shortcuts
    }

    // Older stored JSON has no symbol/color.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        bundleIDs = try c.decode([String].self, forKey: .bundleIDs)
        symbol = try c.decodeIfPresent(String.self, forKey: .symbol) ?? DockStyle.defaultSymbol
        colorHex = try c.decodeIfPresent(String.self, forKey: .colorHex) ?? DockStyle.defaultColor
        logoMode = (try? c.decode(DockLogoMode.self, forKey: .logoMode)) ?? .symbol
        shortcuts = (try? c.decode([StackLink].self, forKey: .shortcuts)) ?? []
    }
}

/// An imported macOS web shortcut (.crwebloc or .webloc), kept in Application Support.
struct StackLink: Codable, Equatable, Sendable, Identifiable {
    var id: UUID
    var name: String
    var url: String
    /// Path to the app-managed copy, preserving Chrome's CrProfile metadata.
    var shortcutPath: String?

    var fileURL: URL? { shortcutPath.map { URL(fileURLWithPath: $0) } }
}

/// One slot of the bar: an app, a dock or an imported web shortcut.
enum StackItem: Codable, Equatable, Sendable, Identifiable {
    case app(String)
    case folder(StackFolder)
    case link(StackLink)

    var id: String {
        switch self {
        case .app(let bundleID): bundleID
        case .folder(let f): f.id.uuidString
        case .link(let l): l.id.uuidString
        }
    }
}

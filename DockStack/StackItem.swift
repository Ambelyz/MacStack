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

    init(id: UUID, name: String, bundleIDs: [String],
         symbol: String = DockStyle.defaultSymbol, colorHex: String = DockStyle.defaultColor,
         logoMode: DockLogoMode = .symbol) {
        self.id = id
        self.name = name
        self.bundleIDs = bundleIDs
        self.symbol = symbol
        self.colorHex = colorHex
        self.logoMode = logoMode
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
    }
}

/// One slot of the bar: an app or a dock.
enum StackItem: Codable, Equatable, Sendable, Identifiable {
    case app(String)
    case folder(StackFolder)

    var id: String {
        switch self {
        case .app(let bundleID): bundleID
        case .folder(let f): f.id.uuidString
        }
    }
}

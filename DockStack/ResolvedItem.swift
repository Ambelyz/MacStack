import Foundation

struct ResolvedFolder: Identifiable {
    let id: UUID
    let name: String
    let symbol: String
    let colorHex: String
    let logoMode: DockLogoMode
    /// Only apps Launch Services can currently resolve; the rest stay hidden in the stored folder.
    let apps: [AppEntry]
    let shortcuts: [StackLink]
}

enum ResolvedItem: Identifiable {
    case app(AppEntry)
    case folder(ResolvedFolder)
    case link(StackLink)

    var id: String {
        switch self {
        case .app(let e): e.id
        case .folder(let f): f.id.uuidString
        case .link(let l): l.id.uuidString
        }
    }

    var name: String {
        switch self {
        case .app(let e): e.name
        case .folder(let f): f.name
        case .link(let l): l.name
        }
    }
}

import Foundation

struct AppEntry: Identifiable, Sendable {
    let bundleID: String
    let url: URL
    let name: String
    var id: String { bundleID }
}

import Foundation
import os

private let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "DockStack", category: "drop")

enum DropRejection: String, Error {
    case notFileURL, notApp, notDirectory, noInfoPlist, noBundleID, ownBundle, duplicate
}

struct DropResult {
    var accepted: [String] = []
    var rejected: [(url: URL, reason: DropRejection)] = []
    var truncated = false

    /// French inline summary; nil when there is nothing to tell the user.
    func message(unresolved: [String]) -> String? {
        var parts: [String] = []
        let ignored = rejected.filter { $0.reason != .duplicate }.count
        if ignored > 0 { parts.append(ignored == 1 ? "1 élément ignoré" : "\(ignored) éléments ignorés") }
        if rejected.contains(where: { $0.reason == .duplicate }) { parts.append("Déjà dans le groupe") }
        if truncated { parts.append("Limite de \(DropValidator.maxAccepted) atteinte") }
        parts += unresolved.map { "\($0) introuvable" }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}

/// Trust boundary: everything dropped or opened passes through here.
enum DropValidator {
    static let maxAccepted = 64
    // Bounds work on hostile drops while letting junk-first drops still reach valid apps.
    static let maxExamined = 1024

    static func validate(_ urls: [URL], excluding: Set<String>) -> DropResult {
        var result = DropResult()
        var seen = excluding
        for url in urls.prefix(maxExamined) {
            switch check(url) {
            case .failure(let reason):
                reject(url, reason, &result)
            case .success(let id):
                guard seen.insert(id).inserted else { reject(url, .duplicate, &result); continue }
                if result.accepted.count >= maxAccepted { result.truncated = true; return result }
                result.accepted.append(id)
            }
        }
        if urls.count > maxExamined { result.truncated = true }
        return result
    }

    private static func reject(_ url: URL, _ reason: DropRejection, _ result: inout DropResult) {
        log.notice("Rejected \(url.path, privacy: .private): \(reason.rawValue, privacy: .public)")
        result.rejected.append((url, reason))
    }

    private static func check(_ url: URL) -> Result<String, DropRejection> {
        guard url.isFileURL else { return .failure(.notFileURL) }
        let resolved = url.resolvingSymlinksInPath()
        guard resolved.pathExtension.lowercased() == "app" else { return .failure(.notApp) }
        var isDir: ObjCBool = false
        let fm = FileManager.default
        guard fm.fileExists(atPath: resolved.path, isDirectory: &isDir), isDir.boolValue else { return .failure(.notDirectory) }
        guard fm.fileExists(atPath: resolved.appendingPathComponent("Contents/Info.plist").path) else { return .failure(.noInfoPlist) }
        guard let id = Bundle(url: resolved)?.bundleIdentifier else { return .failure(.noBundleID) }
        guard id != Bundle.main.bundleIdentifier else { return .failure(.ownBundle) }
        return .success(id)
    }
}

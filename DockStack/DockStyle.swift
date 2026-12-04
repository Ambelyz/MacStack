import AppKit
import SwiftUI
import os

private let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "DockStack", category: "dockstyle")

/// Curated logos and colors for docks, plus validation of what comes back from disk.
enum DockStyle {
    static let defaultSymbol = "folder.fill"
    static let defaultColor = "#0A84FF"

    static let symbols = [
        "folder.fill", "sparkles", "brain.head.profile", "bubble.left.and.bubble.right.fill", "terminal.fill",
        "chevron.left.forwardslash.chevron.right", "hammer.fill", "paintbrush.fill", "paintpalette.fill", "photo.fill",
        "camera.fill", "film.fill", "music.note", "headphones", "gamecontroller.fill", "book.fill", "graduationcap.fill",
        "briefcase.fill", "chart.bar.fill", "envelope.fill", "message.fill", "phone.fill", "calendar", "checklist",
        "doc.text.fill", "folder.badge.gearshape", "gearshape.fill", "wrench.and.screwdriver.fill", "globe", "safari.fill",
        "cart.fill", "creditcard.fill", "house.fill", "heart.fill", "star.fill", "bolt.fill", "flame.fill", "leaf.fill",
        "cloud.fill", "lock.fill", "shield.fill", "cpu", "server.rack", "network", "wifi", "airplane", "car.fill",
        "mappin.and.ellipse",
    ]

    static let presetColors = [
        "#FF453A", "#FF9F0A", "#FFD60A", "#30D158", "#66D4CF", "#40C8E0",
        "#0A84FF", "#5E5CE6", "#BF5AF2", "#FF375F", "#AC8E68", "#FFFFFF",
    ]

    /// Curated symbols this macOS can actually draw; the rest are logged once and left out of the picker.
    static let availableSymbols: [String] = symbols.filter { name in
        let ok = NSImage(systemSymbolName: name, accessibilityDescription: nil) != nil
        if !ok { log.notice("SF Symbol \(name, privacy: .public) is unavailable on this macOS; hidden from the logo picker") }
        return ok
    }

    static func validSymbol(_ s: String) -> String {
        if symbols.contains(s) { return s }
        log.notice("Unknown dock symbol \(s, privacy: .public); using default")
        return defaultSymbol
    }

    /// `#RRGGBB`, normalised to upper case.
    static func validColor(_ s: String) -> String {
        if isHex(s) { return s.uppercased() }
        log.notice("Invalid dock color \(s, privacy: .public); using default")
        return defaultColor
    }

    static func isHex(_ s: String) -> Bool {
        s.count == 7 && s.first == "#" && s.dropFirst().allSatisfy(\.isHexDigit)
    }

    static func rgb(fromHex hex: String) -> (r: Double, g: Double, b: Double)? {
        guard isHex(hex), let v = UInt32(hex.dropFirst(), radix: 16) else { return nil }
        return (Double((v >> 16) & 0xFF) / 255, Double((v >> 8) & 0xFF) / 255, Double(v & 0xFF) / 255)
    }

    static func hex(r: Double, g: Double, b: Double) -> String {
        func byte(_ x: Double) -> Int { Int((min(max(x, 0), 1) * 255).rounded()) }
        return String(format: "#%02X%02X%02X", byte(r), byte(g), byte(b))
    }

    static func color(_ hex: String) -> Color {
        let c = rgb(fromHex: hex) ?? rgb(fromHex: defaultColor) ?? (0, 0.5, 1)
        return Color(.sRGB, red: c.r, green: c.g, blue: c.b)
    }

    static func hex(from color: Color) -> String {
        guard let c = NSColor(color).usingColorSpace(.sRGB) else {
            log.error("Could not convert the chosen color to sRGB; keeping default")
            return defaultColor
        }
        return hex(r: c.redComponent, g: c.greenComponent, b: c.blueComponent)
    }
}

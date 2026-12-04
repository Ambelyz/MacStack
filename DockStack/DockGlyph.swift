import SwiftUI

/// A dock's logo: an SF Symbol in the chosen color, on a rounded glass square (or bare, for small rows).
struct DockGlyph: View {
    let symbol: String
    let colorHex: String
    let size: CGFloat
    var glassSquare = true

    var body: some View {
        let icon = Image(systemName: symbol)
            .font(.system(size: size * 0.5, weight: .medium))
            .symbolRenderingMode(.hierarchical)
            .foregroundStyle(DockStyle.color(colorHex))
            .frame(width: size, height: size)
        if glassSquare {
            icon.modifier(GlassBackground(shape: RoundedRectangle(cornerRadius: size * 0.225, style: .continuous)))
        } else {
            icon
        }
    }
}

/// Uses the dock's own apps as its badge while preserving the same glass tile treatment.
struct DockLogo: View {
    let folder: ResolvedFolder
    let size: CGFloat
    var glassSquare = true

    var body: some View {
        Group {
            if folder.logoMode == .appIcons && !folder.apps.isEmpty {
                if glassSquare {
                    iconGrid.modifier(GlassBackground(shape: RoundedRectangle(cornerRadius: size * 0.225, style: .continuous)))
                } else {
                    iconGrid
                }
            } else {
                DockGlyph(symbol: folder.symbol, colorHex: folder.colorHex, size: size, glassSquare: glassSquare)
            }
        }
    }

    private var iconGrid: some View {
        let icons = Array(folder.apps.prefix(4))
        return LazyVGrid(columns: [GridItem(.flexible(), spacing: size * 0.06),
                                   GridItem(.flexible(), spacing: size * 0.06)],
                         spacing: size * 0.06) {
            ForEach(icons) { app in
                Image(nsImage: NSWorkspace.shared.icon(forFile: app.url.path))
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: size * 0.41, height: size * 0.41)
                    .clipShape(RoundedRectangle(cornerRadius: size * 0.09, style: .continuous))
            }
        }
        .frame(width: size * 0.84, height: size * 0.84)
        .frame(width: size, height: size)
    }
}
